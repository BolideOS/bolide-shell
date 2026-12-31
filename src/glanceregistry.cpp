/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 * BSD License — see project root for full text.
 */

#include "glanceregistry.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusError>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QStandardPaths>

GlanceRegistry *GlanceRegistry::s_instance = nullptr;

// QtDBus hands the maps and lists nested inside an a{sv} argument over as
// opaque QDBusArgument values, which QML cannot read. Rebuild them as
// QVariantMap / QVariantList / QStringList so that records such as the
// glance `detail` and `route` maps reach QML intact.
static QVariant plainVariant(const QVariant &value)
{
    if (value.userType() != qMetaTypeId<QDBusArgument>())
        return value;

    const QDBusArgument argument = value.value<QDBusArgument>();
    if (argument.currentType() != QDBusArgument::ArrayType
        && argument.currentType() != QDBusArgument::MapType)
        return value;

    const QString signature = argument.currentSignature();
    if (signature == QLatin1String("as"))
        return qdbus_cast<QStringList>(argument);
    if (signature == QLatin1String("av")) {
        QVariantList list = qdbus_cast<QVariantList>(argument);
        for (QVariant &item : list)
            item = plainVariant(item);
        return list;
    }
    if (signature == QLatin1String("a{sv}")) {
        QVariantMap map;
        argument.beginMap();
        while (!argument.atEnd()) {
            QString key;
            QVariant item;
            argument.beginMapEntry();
            argument >> key >> item;
            argument.endMapEntry();
            map.insert(key, plainVariant(item));
        }
        argument.endMap();
        return map;
    }
    return value;
}

GlanceRegistry *GlanceRegistry::instance()
{
    if (!s_instance)
        s_instance = new GlanceRegistry();
    return s_instance;
}

GlanceRegistry::GlanceRegistry(QObject *parent)
    : QObject(parent)
{
    s_instance = this;

    // Persist only app/desktop discovery metadata. Live metric values stay
    // in memory so health refreshes never wake storage.
    m_saveTimer.setSingleShot(true);
    m_saveTimer.setInterval(2000);
    connect(&m_saveTimer, &QTimer::timeout, this, &GlanceRegistry::saveToDisk);
    m_changeTimer.setSingleShot(true);
    m_changeTimer.setInterval(50);
    connect(
        &m_changeTimer, &QTimer::timeout,
        this, &GlanceRegistry::glancesChanged);

    loadFromDisk();
}

bool GlanceRegistry::registerService()
{
    QDBusConnection bus = QDBusConnection::sessionBus();

    if (!bus.registerObject(QStringLiteral("/org/bolideos/Glances"),
                            this,
                            QDBusConnection::ExportAllSlots
                            | QDBusConnection::ExportAllSignals)) {
        qWarning("GlanceRegistry: failed to register D-Bus object: %s",
                 qPrintable(bus.lastError().message()));
        return false;
    }

    if (!bus.registerService(QStringLiteral("org.bolideos.Glances"))) {
        qWarning("GlanceRegistry: failed to register D-Bus service: %s",
                 qPrintable(bus.lastError().message()));
        return false;
    }

    return true;
}

// ── D-Bus methods ──────────────────────────────────────────────────

void GlanceRegistry::registerGlance(const QString &appId,
                                    const QString &glanceId,
                                    const QVariantMap &data)
{
    QString key = appId + "/" + glanceId;

    QVariantMap g;
    for (auto it = data.constBegin(); it != data.constEnd(); ++it)
        g.insert(it.key(), plainVariant(it.value()));
    g[QStringLiteral("appId")] = appId;
    g[QStringLiteral("glanceId")] = glanceId;

    bool mappingChanged = false;
    QString desktop = data.value("desktopFile").toString();
    if (!desktop.isEmpty()) {
        // Store mapping: basename without extension → appId
        // e.g. "bolide-fitness.desktop" → "org.bolide.fitness"
        QString base = QFileInfo(desktop).completeBaseName();
        if (m_desktopToAppId.value(base) != appId) {
            m_desktopToAppId[base] = appId;
            mappingChanged = true;
        }
    }

    m_glances[key] = g;
    if (mappingChanged)
        m_saveTimer.start();

    emit glanceUpdated(appId, glanceId, g);
    m_changeTimer.start();
}

void GlanceRegistry::removeGlance(const QString &appId,
                                  const QString &glanceId)
{
    QString key = appId + "/" + glanceId;
    if (m_glances.remove(key)) {
        m_changeTimer.start();
    }
}

void GlanceRegistry::removeApp(const QString &appId)
{
    bool changed = false;
    auto it = m_glances.begin();
    while (it != m_glances.end()) {
        if (it.key().startsWith(appId + "/")) {
            it = m_glances.erase(it);
            changed = true;
        } else {
            ++it;
        }
    }
    if (changed) {
        m_changeTimer.start();
    }
}

void GlanceRegistry::openWorkouts()
{
    emit workoutsRequested();
}

void GlanceRegistry::openGlances()
{
    emit glancesRequested();
}

void GlanceRegistry::openSettingsPage(const QString &pageKey)
{
    emit settingsPageRequested(pageKey);
}

void GlanceRegistry::activateGlance(
    const QString &appId, const QString &glanceId)
{
    const QString key = appId + "/" + glanceId;
    const auto glance = m_glances.constFind(key);
    if (glance == m_glances.constEnd()) {
        qWarning(
            "GlanceRegistry: requested glance is unavailable: %s",
            qPrintable(key));
        return;
    }
    emit glanceActivationRequested(glance.value());
}

QVariantList GlanceRegistry::allGlances() const
{
    QVariantList list;
    for (auto it = m_glances.constBegin(); it != m_glances.constEnd(); ++it)
        list.append(it.value());
    return list;
}

// ── QML helpers ────────────────────────────────────────────────────

QVariantMap GlanceRegistry::glanceForApp(const QString &desktopPath) const
{
    // desktopPath looks like:
    //   "/usr/share/applications/bolide-fitness.desktop"
    // Extract basename without extension
    QString base = QFileInfo(desktopPath).completeBaseName();
    QString appId = m_desktopToAppId.value(base);
    if (appId.isEmpty())
        return QVariantMap();

    // Return the first glance for this app
    for (auto it = m_glances.constBegin(); it != m_glances.constEnd(); ++it) {
        if (it.key().startsWith(appId + "/"))
            return it.value();
    }
    return QVariantMap();
}

bool GlanceRegistry::hasGlance(const QString &desktopPath) const
{
    QString base = QFileInfo(desktopPath).completeBaseName();
    return m_desktopToAppId.contains(base);
}

QVariant GlanceRegistry::glanceValue(const QString &appId,
                                     const QString &glanceId,
                                     const QString &key) const
{
    return m_glances.value(appId + QLatin1Char('/') + glanceId).value(key);
}

// ── Persistence ────────────────────────────────────────────────────

static QString glanceFilePath()
{
    QString dir = QStandardPaths::writableLocation(QStandardPaths::ConfigLocation)
                  + "/bolide-shell";
    QDir().mkpath(dir);
    return dir + "/glances.json";
}

void GlanceRegistry::loadFromDisk()
{
    QFile f(glanceFilePath());
    if (!f.open(QIODevice::ReadOnly))
        return;

    QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    if (!doc.isObject())
        return;

    QJsonObject root = doc.object();

    // Load desktop→appId mapping
    QJsonObject mapping = root.value("desktopMapping").toObject();
    for (auto it = mapping.constBegin(); it != mapping.constEnd(); ++it)
        m_desktopToAppId[it.key()] = it.value().toString();

    // Metric snapshots are deliberately not restored. Their owner must
    // republish live or explicitly unavailable values after startup.
}

void GlanceRegistry::saveToDisk()
{
    QJsonObject root;

    // Save desktop→appId mapping
    QJsonObject mapping;
    for (auto it = m_desktopToAppId.constBegin();
         it != m_desktopToAppId.constEnd(); ++it)
        mapping[it.key()] = it.value();
    root["desktopMapping"] = mapping;

    QFile f(glanceFilePath());
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate))
        f.write(QJsonDocument(root).toJson(QJsonDocument::Compact));
}
