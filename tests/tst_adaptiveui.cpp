#include <QGuiApplication>
#include <QAbstractListModel>
#include <QDateTime>
#include <QJSValue>
#include <QObject>
#include <QPointer>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QtQml>
#include <QtTest>

#include <memory>

#include "fontcatalog.h"
#include "gesturefilterarea.h"

class MockConfigurationValue : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString key READ key WRITE setKey NOTIFY keyChanged)
    Q_PROPERTY(QVariant defaultValue READ defaultValue WRITE setDefaultValue
                   NOTIFY defaultValueChanged)
    Q_PROPERTY(QVariant value READ value WRITE setValue NOTIFY valueChanged)

public:
    QString key() const { return m_key; }
    void setKey(const QString &key)
    {
        if (m_key != key) {
            m_key = key;
            emit keyChanged();
        }
    }

    QVariant defaultValue() const { return m_default; }
    void setDefaultValue(const QVariant &value)
    {
        if (m_default != value) {
            m_default = value;
            emit defaultValueChanged();
            if (!m_value.isValid())
                emit valueChanged();
        }
    }

    QVariant value() const
    {
        return m_value.isValid() ? m_value : m_default;
    }
    void setValue(const QVariant &value)
    {
        if (m_value != value) {
            m_value = value;
            emit valueChanged();
        }
    }

signals:
    void keyChanged();
    void defaultValueChanged();
    void valueChanged();

private:
    QString m_key;
    QVariant m_default;
    QVariant m_value;
};

class MockDBus : public QObject
{
    Q_OBJECT

public:
    enum BusType { SystemBus = 0, SessionBus = 1 };
    Q_ENUM(BusType)
};

class MockDBusInterface : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int bus READ bus WRITE setBus NOTIFY busChanged)
    Q_PROPERTY(QString service READ service WRITE setService NOTIFY serviceChanged)
    Q_PROPERTY(QString path READ path WRITE setPath NOTIFY pathChanged)
    Q_PROPERTY(QString iface READ iface WRITE setIface NOTIFY ifaceChanged)
    Q_PROPERTY(bool signalsEnabled READ signalsEnabled WRITE setSignalsEnabled
                   NOTIFY signalsEnabledChanged)

public:
    int bus() const { return m_bus; }
    void setBus(int bus)
    {
        if (m_bus != bus) {
            m_bus = bus;
            emit busChanged();
        }
    }

    QString service() const { return m_service; }
    void setService(const QString &service)
    {
        if (m_service != service) {
            m_service = service;
            emit serviceChanged();
        }
    }

    QString path() const { return m_path; }
    void setPath(const QString &path)
    {
        if (m_path != path) {
            m_path = path;
            emit pathChanged();
        }
    }

    QString iface() const { return m_iface; }
    void setIface(const QString &iface)
    {
        if (m_iface != iface) {
            m_iface = iface;
            emit ifaceChanged();
        }
    }

    bool signalsEnabled() const { return m_signalsEnabled; }
    void setSignalsEnabled(bool enabled)
    {
        if (m_signalsEnabled != enabled) {
            m_signalsEnabled = enabled;
            emit signalsEnabledChanged();
        }
    }

    Q_INVOKABLE void typedCall(
        const QString &, const QVariantList & = {},
        const QJSValue & = {}, const QJSValue & = {}) {}
    Q_INVOKABLE void call(
        const QString &, const QVariantList & = {}) {}
    Q_INVOKABLE QVariant getProperty(const QString &) { return {}; }

signals:
    void busChanged();
    void serviceChanged();
    void pathChanged();
    void ifaceChanged();
    void signalsEnabledChanged();

private:
    int m_bus = MockDBus::SystemBus;
    QString m_service;
    QString m_path;
    QString m_iface;
    bool m_signalsEnabled = false;
};

class MockDisplaySettings : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int brightness READ brightness WRITE setBrightness
                   NOTIFY brightnessChanged)

public:
    int brightness() const { return m_brightness; }
    void setBrightness(int brightness)
    {
        if (m_brightness != brightness) {
            m_brightness = brightness;
            emit brightnessChanged();
        }
    }

signals:
    void brightnessChanged();

private:
    int m_brightness = 50;
};

class MockDateTimeSettings : public QObject
{
    Q_OBJECT

public:
    Q_INVOKABLE void setTime(int, int) {}
    Q_INVOKABLE void setDate(const QDateTime &) {}
};

class MockLanguageModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(int currentIndex READ currentIndex CONSTANT)

public:
    enum UpdateMode { UpdateWithoutReboot = 0 };
    Q_ENUM(UpdateMode)

    int currentIndex() const { return 0; }
    int rowCount(const QModelIndex &parent = {}) const override
    {
        return parent.isValid() ? 0 : 2;
    }
    QVariant data(const QModelIndex &index, int role) const override
    {
        if (!index.isValid() || role != Qt::DisplayRole)
            return {};
        return languageName(index.row());
    }

    Q_INVOKABLE QString languageName(int index) const
    {
        return index == 0 ? QStringLiteral("English")
                          : QStringLiteral("العربية");
    }
    Q_INVOKABLE QString locale(int index) const
    {
        return index == 0 ? QStringLiteral("en_US")
                          : QStringLiteral("ar_EG");
    }
    Q_INVOKABLE void setSystemLocale(const QString &, int) {}
};

class MockBluetoothStatus : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool powered READ powered WRITE setPowered NOTIFY poweredChanged)
    Q_PROPERTY(bool connected READ connected CONSTANT)

public:
    bool powered() const { return m_powered; }
    void setPowered(bool powered)
    {
        if (m_powered != powered) {
            m_powered = powered;
            emit poweredChanged();
        }
    }
    bool connected() const { return false; }

signals:
    void poweredChanged();

private:
    bool m_powered = true;
};

class MockAboutSettings : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString operatingSystemName READ operatingSystemName CONSTANT)
    Q_PROPERTY(QString softwareVersion READ softwareVersion CONSTANT)
    Q_PROPERTY(QString wlanMacAddress READ wlanMacAddress CONSTANT)
    Q_PROPERTY(QString imei READ imei CONSTANT)
    Q_PROPERTY(QString serial READ serial CONSTANT)

public:
    QString operatingSystemName() const { return QStringLiteral("BolideOS"); }
    QString softwareVersion() const { return QStringLiteral("test"); }
    QString wlanMacAddress() const { return QStringLiteral("00:00:00:00:00:00"); }
    QString imei() const { return {}; }
    QString serial() const { return QStringLiteral("OFFSCREEN"); }
    Q_INVOKABLE qint64 totalDiskSpace() const { return 8000000000LL; }
    Q_INVOKABLE qint64 availableDiskSpace() const { return 4000000000LL; }
};

class MockDiskUsage : public QObject
{
    Q_OBJECT
};

class MockSysInfo : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int uptime READ uptime CONSTANT)
    Q_PROPERTY(QList<qreal> loads READ loads CONSTANT)
    Q_PROPERTY(int threads READ threads CONSTANT)
    Q_PROPERTY(qulonglong totalRam READ totalRam CONSTANT)
    Q_PROPERTY(qulonglong freeRam READ freeRam CONSTANT)
    Q_PROPERTY(qulonglong memUnit READ memUnit CONSTANT)

public:
    int uptime() const { return 3600; }
    QList<qreal> loads() const { return {0.1, 0.2, 0.3}; }
    int threads() const { return 12; }
    qulonglong totalRam() const { return 512; }
    qulonglong freeRam() const { return 256; }
    qulonglong memUnit() const { return 1048576; }
    Q_INVOKABLE void refresh() {}
};

class MockVolumeControl : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int volume READ volume WRITE setVolume NOTIFY volumeChanged)

public:
    int volume() const { return m_volume; }
    void setVolume(int volume)
    {
        if (m_volume != volume) {
            m_volume = volume;
            emit volumeChanged();
        }
    }

signals:
    void volumeChanged();

private:
    int m_volume = 50;
};

class MockWallClock : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QDateTime time READ time CONSTANT)
    Q_PROPERTY(int updateFrequency READ updateFrequency
                   WRITE setUpdateFrequency NOTIFY updateFrequencyChanged)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)

public:
    enum UpdateFrequency { Second = 0, Minute = 1 };
    Q_ENUM(UpdateFrequency)

    QDateTime time() const
    {
        return QDateTime::currentDateTime();
    }
    int updateFrequency() const { return m_updateFrequency; }
    void setUpdateFrequency(int frequency)
    {
        if (m_updateFrequency != frequency) {
            m_updateFrequency = frequency;
            emit updateFrequencyChanged();
        }
    }
    bool enabled() const { return m_enabled; }
    void setEnabled(bool enabled)
    {
        if (m_enabled != enabled) {
            m_enabled = enabled;
            emit enabledChanged();
        }
    }

signals:
    void updateFrequencyChanged();
    void enabledChanged();

private:
    int m_updateFrequency = Minute;
    bool m_enabled = true;
};

class MockFileInfo : public QObject
{
    Q_OBJECT

public:
    Q_INVOKABLE bool exists(const QString &) const { return false; }
};

class MockDeviceSpecs : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool hasRoundScreen READ hasRoundScreen
                   WRITE setHasRoundScreen NOTIFY hasRoundScreenChanged)
    Q_PROPERTY(bool needsBurnInProtection READ needsBurnInProtection CONSTANT)
    Q_PROPERTY(bool hasSpeaker READ hasSpeaker CONSTANT)
    Q_PROPERTY(bool hasWlan READ hasWlan CONSTANT)
    Q_PROPERTY(QString buildID READ buildID CONSTANT)
    Q_PROPERTY(QString machineName READ machineName CONSTANT)
    Q_PROPERTY(QString hostname READ hostname CONSTANT)

public:
    bool hasRoundScreen() const { return m_hasRoundScreen; }
    void setHasRoundScreen(bool round)
    {
        if (m_hasRoundScreen != round) {
            m_hasRoundScreen = round;
            emit hasRoundScreenChanged();
        }
    }
    bool needsBurnInProtection() const { return false; }
    bool hasSpeaker() const { return true; }
    bool hasWlan() const { return true; }
    QString buildID() const { return QStringLiteral("host-build"); }
    QString machineName() const { return QStringLiteral("host-watch"); }
    QString hostname() const { return QStringLiteral("host"); }

signals:
    void hasRoundScreenChanged();

private:
    bool m_hasRoundScreen = false;
};

static MockDeviceSpecs *s_deviceSpecs = nullptr;

class MockPowerdDisplay : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool serviceAvailable READ serviceAvailable CONSTANT)
    Q_PROPERTY(bool stateKnown READ stateKnown CONSTANT)
    Q_PROPERTY(bool tapEnabled READ tapEnabled NOTIFY tapEnabledChanged)
    Q_PROPERTY(QString fault READ fault CONSTANT)
    Q_PROPERTY(QString stateStatus READ stateStatus CONSTANT)
    Q_PROPERTY(bool batteryKnown READ batteryKnown CONSTANT)
    Q_PROPERTY(int batteryLevel READ batteryLevel CONSTANT)
    Q_PROPERTY(bool charging READ charging CONSTANT)
    Q_PROPERTY(bool chargingVisualActive READ charging CONSTANT)

public:
    bool serviceAvailable() const { return true; }
    bool stateKnown() const { return false; }
    bool tapEnabled() const { return m_tapEnabled; }
    QString fault() const { return QString(); }
    QString stateStatus() const { return QStringLiteral("unknown"); }
    bool batteryKnown() const { return true; }
    int batteryLevel() const { return 100; }
    bool charging() const { return true; }

    Q_INVOKABLE void setTapEnabled(bool enabled)
    {
        if (m_tapEnabled != enabled) {
            m_tapEnabled = enabled;
            emit tapEnabledChanged();
        }
    }

signals:
    void tapEnabledChanged();

private:
    bool m_tapEnabled = false;
};

class MockFitnessHost : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)
    Q_PROPERTY(QString error READ error NOTIFY readyChanged)
    Q_PROPERTY(QUrl qmlEntryUrl READ qmlEntryUrl CONSTANT)
    Q_PROPERTY(QVariantMap activeGlance READ activeGlance NOTIFY activeGlanceChanged)
    Q_PROPERTY(bool preparedFitnessComponentReady READ ready NOTIFY readyChanged)
    Q_PROPERTY(int workoutRequests READ workoutRequests
                   NOTIFY workoutRequestsChanged)

public:
    bool ready() const { return m_ready; }
    QString error() const { return m_ready ? QString() : QStringLiteral("Fitness unavailable"); }
    QUrl qmlEntryUrl() const { return QUrl::fromLocalFile(QStringLiteral(MOCK_FITNESS_VIEW)); }
    QVariantMap activeGlance() const { return m_activeGlance; }
    int workoutRequests() const { return m_workoutRequests; }

    Q_INVOKABLE void requestWorkoutsPage()
    {
        closeGlance();
        ++m_workoutRequests;
        emit workoutRequestsChanged();
        emit workoutsPageRequested();
    }
    Q_INVOKABLE void preload()
    {
        if (!m_ready) {
            m_ready = true;
            emit readyChanged();
        }
    }
    Q_INVOKABLE void setDisplayOn(bool) {}
    Q_INVOKABLE void setViewActive(bool) {}
    Q_INVOKABLE void markWorkoutsViewReady() {}
    Q_INVOKABLE void closeGlance() { openGlance({}); }
    Q_INVOKABLE void openGlance(const QVariantMap &data)
    {
        if (m_activeGlance != data) {
            m_activeGlance = data;
            emit activeGlanceChanged();
        }
    }

signals:
    void readyChanged();
    void activeGlanceChanged();
    void workoutsPageRequested();
    void workoutRequestsChanged();
    void glancesPageRequested();

private:
    bool m_ready = false;
    QVariantMap m_activeGlance;
    int m_workoutRequests = 0;
};

class MockGlanceRegistry : public QObject
{
    Q_OBJECT

public:
    Q_INVOKABLE QVariantList allGlances() const { return {}; }

signals:
    void glancesChanged();
    void glanceActivationRequested(const QVariantMap &data);
    void settingsPageRequested(const QString &key);
};

class MockLayerStack : public QObject
{
    Q_OBJECT

public:
    Q_INVOKABLE QObject *push(
        const QVariant &, const QVariantMap & = {})
    {
        return nullptr;
    }
    Q_INVOKABLE bool pop(QObject *) { return true; }
};

class TestAdaptiveUi : public QObject
{
    Q_OBJECT

private slots:
    void initTestCase();
    void cleanupTestCase();
    void menuRowsGrowAndWrapAtExtraLarge();
    void longGlanceValueReflowsAtExtraLarge();
    void displayPreferencesScrollAndUpdateImmediately();
    void roundAndRtlLayoutsStayInsideViewport();
    void authoritativeControlsKeepBindings();
    void everySettingsRouteLoadsAndReopens();
    void batteryHistoryScrollsBelowTheProfile();
    void nestedEditorsLoadAtMaximumScale();
    void actualWatchfaceHoldOnlyCommitsAfterStationaryPress_data();
    void actualWatchfaceHoldOnlyCommitsAfterStationaryPress();
    void watchfaceChooserSelectAndCancelAreExplicit();
    void actualGlanceSwipeReturnsToWatchFaceFromBeginning_data();
    void actualGlanceSwipeReturnsToWatchFaceFromBeginning();
    void glanceOpensFullDetailAndBackRespectsOrigin();

private:
    void applyScale(
        const QString &text,
        const QString &control,
        const QString &family = {});
    QString readString(const char *method) const;
    QQuickItem *findItem(const char *name) const;

    QQmlEngine *m_engine = nullptr;
    QQuickWindow *m_window = nullptr;
    QObject *m_root = nullptr;
    QQuickWindow *m_settingsWindow = nullptr;
    QObject *m_settingsRoot = nullptr;
    MockPowerdDisplay m_powerd;
    MockFitnessHost m_fitnessHost;
    MockGlanceRegistry m_glanceRegistry;
    MockLayerStack m_layerStack;
};

void TestAdaptiveUi::initTestCase()
{
    m_engine = new QQmlEngine;
    m_engine->addImportPath(QStringLiteral(SHELL_MOCK_QML_DIR));
    m_engine->rootContext()->setContextProperty(
        QStringLiteral("powerdDisplay"), &m_powerd);
    m_engine->rootContext()->setContextProperty(
        QStringLiteral("fitnessHost"), &m_fitnessHost);
    m_engine->rootContext()->setContextProperty(
        QStringLiteral("glanceRegistry"), &m_glanceRegistry);
    m_engine->rootContext()->setContextProperty(
        QStringLiteral("layerStack"), &m_layerStack);
    m_engine->rootContext()->setContextProperty(
        QStringLiteral("kernelVersion"), QStringLiteral("host"));
    m_engine->rootContext()->setContextProperty(
        QStringLiteral("qtVersion"), QStringLiteral("5.15"));

    QQmlComponent component(
        m_engine, QUrl::fromLocalFile(QStringLiteral(ADAPTIVE_QML_TEST)));
    QVERIFY2(component.status() == QQmlComponent::Ready,
             qPrintable(component.errorString()));
    m_root = component.create();
    QVERIFY2(m_root, qPrintable(component.errorString()));

    m_window = new QQuickWindow;
    m_window->setWidth(320);
    m_window->setHeight(360);
    auto *rootItem = qobject_cast<QQuickItem *>(m_root);
    QVERIFY(rootItem);
    rootItem->setParentItem(m_window->contentItem());
    m_window->show();
    QVERIFY(QTest::qWaitForWindowExposed(m_window));
    QTRY_VERIFY_WITH_TIMEOUT(rootItem->width() == 320, 3000);

    QQmlComponent settingsComponent(
        m_engine, QUrl::fromLocalFile(
            QStringLiteral(SETTINGS_MAIN_QML)));
    QVERIFY2(settingsComponent.status() == QQmlComponent::Ready,
             qPrintable(settingsComponent.errorString()));
    m_settingsRoot = settingsComponent.create();
    QVERIFY2(m_settingsRoot,
             qPrintable(settingsComponent.errorString()));
    m_settingsWindow = new QQuickWindow;
    m_settingsWindow->setWidth(320);
    m_settingsWindow->setHeight(360);
    auto *settingsItem =
        qobject_cast<QQuickItem *>(m_settingsRoot);
    QVERIFY(settingsItem);
    settingsItem->setWidth(320);
    settingsItem->setHeight(360);
    settingsItem->setParentItem(m_settingsWindow->contentItem());
    m_settingsWindow->show();
    QVERIFY(QTest::qWaitForWindowExposed(m_settingsWindow));
    QTRY_VERIFY_WITH_TIMEOUT(
        settingsItem->width() == 320, 3000);
}

void TestAdaptiveUi::cleanupTestCase()
{
    if (m_window)
        m_window->close();
    delete m_root;
    delete m_window;
    if (m_settingsWindow)
        m_settingsWindow->close();
    delete m_settingsRoot;
    delete m_settingsWindow;
    delete m_engine;
}

void TestAdaptiveUi::applyScale(
    const QString &text,
    const QString &control,
    const QString &family)
{
    QVERIFY(QMetaObject::invokeMethod(
        m_root,
        "applyScale",
        Q_ARG(QVariant, text),
        Q_ARG(QVariant, control),
        Q_ARG(QVariant, family)));
    QTest::qWait(50);
}

QString TestAdaptiveUi::readString(const char *method) const
{
    QVariant value;
    if (!QMetaObject::invokeMethod(
            m_root, method, Q_RETURN_ARG(QVariant, value)))
        return {};
    return value.toString();
}

QQuickItem *TestAdaptiveUi::findItem(const char *name) const
{
    return m_root->findChild<QQuickItem *>(QString::fromLatin1(name));
}

void TestAdaptiveUi::menuRowsGrowAndWrapAtExtraLarge()
{
    auto *compact = findItem("compactItem");
    QVERIFY(compact);
    compact->setProperty("visible", true);
    compact->setProperty(
        "title",
        "Battery Profile Manager — very long localized RTL-safe label");

    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    const qreal standardHeight = compact->height();
    const qreal standardFont =
        compact->property("labelFontSize").toReal();
    QVERIFY(standardHeight >= 44);

    auto *label = compact->findChild<QQuickItem *>(
        QStringLiteral("adaptiveMenuLabel"));
    QVERIFY(label);
    QVERIFY(label->x() >= -0.5);
    QVERIFY(label->x() + label->width() <= compact->width() + 0.5);

    applyScale(
        QStringLiteral("extra-large"),
        QStringLiteral("extra-large"),
        QStringLiteral("DejaVu Sans"));
    QTRY_VERIFY_WITH_TIMEOUT(
        compact->height() >= 60
        && compact->height() > standardHeight, 3000);
    QVERIFY(label->height() <= compact->height());
    QVERIFY(compact->property("labelFontSize").toReal()
            > standardFont);
}

void TestAdaptiveUi::longGlanceValueReflowsAtExtraLarge()
{
    applyScale(QStringLiteral("extra-large"), QStringLiteral("extra-large"),
               QStringLiteral("DejaVu Sans"));
    QQmlComponent component(m_engine, QUrl(QStringLiteral("qrc:/qml/GlanceSummaryRow.qml")));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    QScopedPointer<QObject> object(component.create());
    auto *row = qobject_cast<QQuickItem *>(object.data());
    QVERIFY(row);
    row->setWidth(230);
    row->setProperty("cardData", QVariantMap{
        {QStringLiteral("title"), QStringLiteral("Training Readiness")},
        {QStringLiteral("label"), QStringLiteral("No data")},
        {QStringLiteral("valueRight"), QStringLiteral("Awaiting another measurement")}
    });
    auto *value = row->findChild<QQuickItem *>(QStringLiteral("glanceSummaryValue"));
    QVERIFY(value);
    QTRY_VERIFY(row->property("stackSummary").toBool());
    QTRY_VERIFY(value->property("lineCount").toInt() > 1);
    QVERIFY(!value->property("truncated").toBool());
    row->setHeight(row->property("preferredHeight").toReal());
    const auto bounds = value->mapRectToItem(row, value->boundingRect());
    QVERIFY(row->boundingRect().contains(bounds));
}

void TestAdaptiveUi::displayPreferencesScrollAndUpdateImmediately()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *flickable = findItem("displayPreferencesFlickable");
    auto *textOption = findItem("textSizeOption");
    auto *controlOption = findItem("controlSizeOption");
    auto *fontOption = findItem("fontFamilyOption");
    QVERIFY(flickable);
    QVERIFY(textOption);
    QVERIFY(controlOption);
    QVERIFY(fontOption);

    QVERIFY(QMetaObject::invokeMethod(
        textOption, "choose", Q_ARG(QVariant, 1)));
    QTRY_COMPARE_WITH_TIMEOUT(readString("textSize"),
                              QStringLiteral("large"), 3000);
    QVERIFY(QMetaObject::invokeMethod(
        controlOption, "choose", Q_ARG(QVariant, 2)));
    QTRY_COMPARE_WITH_TIMEOUT(readString("controlSize"),
                              QStringLiteral("extra-large"), 3000);

    const QVariantList fonts =
        fontOption->property("valueArray").toList();
    QVERIFY(fonts.size() > 1);
    QVERIFY(QMetaObject::invokeMethod(
        fontOption, "choose", Q_ARG(QVariant, 1)));
    QTRY_VERIFY_WITH_TIMEOUT(!readString("fontFamily").isEmpty(), 3000);

    QTRY_VERIFY_WITH_TIMEOUT(
        flickable->property("contentHeight").toReal()
            > flickable->height(), 3000);
    QVERIFY(textOption->height() >= 60);
    QVERIFY(controlOption->height() >= 60);
    QVERIFY(fontOption->height() >= 60);
}

void TestAdaptiveUi::roundAndRtlLayoutsStayInsideViewport()
{
    applyScale(
        QStringLiteral("extra-large"),
        QStringLiteral("extra-large"));
    auto *compact = findItem("compactItem");
    auto *label = compact->findChild<QQuickItem *>(
        QStringLiteral("adaptiveMenuLabel"));
    auto *title = findItem("displayPageTitle");
    QVERIFY(compact);
    QVERIFY(label);
    QVERIFY(title);

    title->setProperty(
        "text",
        "Large accessibility settings — very long translated title");
    QVERIFY(s_deviceSpecs);
    s_deviceSpecs->setHasRoundScreen(true);
    QGuiApplication::setLayoutDirection(Qt::RightToLeft);
    QTest::qWait(80);
    QVERIFY(label->x() >= -0.5);
    QVERIFY(label->x() + label->width() <= compact->width() + 0.5);
    QVERIFY(title->height() > 52);
    QVERIFY(title->y() >= -0.5);
    QVERIFY(title->y() + title->height() <= 360.5);
    s_deviceSpecs->setHasRoundScreen(false);
    QGuiApplication::setLayoutDirection(Qt::LeftToRight);
}

void TestAdaptiveUi::authoritativeControlsKeepBindings()
{
    auto *switchProbe = findItem("switchProbe");
    auto *sliderProbe = findItem("sliderProbe");
    QVERIFY(switchProbe);
    QVERIFY(sliderProbe);

    m_root->setProperty("switchState", false);
    QVERIFY(QMetaObject::invokeMethod(switchProbe, "toggle"));
    QTRY_VERIFY(m_root->property("switchState").toBool());
    QTRY_VERIFY(switchProbe->property("checked").toBool());
    m_root->setProperty("switchState", false);
    QTRY_VERIFY(!switchProbe->property("checked").toBool());

    auto *selector = sliderProbe->findChild<QQuickItem *>(
        QStringLiteral("adaptiveSliderSelector"));
    QVERIFY(selector);
    QVERIFY(QMetaObject::invokeMethod(
        selector,
        "select",
        Q_ARG(QVariant, 75)));
    QTRY_COMPARE(m_root->property("sliderValue").toInt(), 75);
    QTRY_COMPARE(selector->property("value").toInt(), 75);
    QVERIFY(QMetaObject::invokeMethod(
        m_root,
        "setSliderValue",
        Q_ARG(QVariant, 20)));
    QTRY_COMPARE(selector->property("value").toInt(), 20);
}

void TestAdaptiveUi::everySettingsRouteLoadsAndReopens()
{
    applyScale(
        QStringLiteral("extra-large"),
        QStringLiteral("extra-large"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    const QStringList routes = {
        "quickpanel", "time", "date", "timezone", "language",
        "bluetooth", "display", "sound", "nightstand",
        "nightstandwatchface", "units", "wallpaper", "watchface",
        "launcher", "usb", "power", "powermanager", "health",
        "about", "theme"
    };

    for (const QString &route : routes) {
        QVERIFY2(QMetaObject::invokeMethod(
                     m_settingsRoot,
                     "openPage",
                     Q_ARG(QVariant, route)),
                 qPrintable(route));
        QTest::qWait(50);
        auto *layer = stack->property("currentLayer").value<QObject *>();
        QVERIFY2(layer, qPrintable(
            QStringLiteral("route %1 did not create a layer").arg(route)));
        QCOMPARE(layer->property("width").toReal(), 320.0);
        QCOMPARE(layer->property("height").toReal(), 360.0);
        QVERIFY(layer->property("visible").toBool());

        if (route == QStringLiteral("time")
                || route == QStringLiteral("date")
                || route == QStringLiteral("language")
                || route == QStringLiteral("usb")) {
            QJSValue pop =
                layer->property("pop").value<QJSValue>();
            QVERIFY2(pop.isCallable(),
                     qPrintable(route + " pop is not callable"));
            pop.call();
            QTRY_VERIFY(!stack->property("currentLayer")
                            .value<QObject *>());
            continue;
        }

        QVariant wentBack;
        QVERIFY2(QMetaObject::invokeMethod(
                     m_settingsRoot,
                     "goBack",
                     Q_RETURN_ARG(QVariant, wentBack)),
                 qPrintable(route));
        QVERIFY(wentBack.toBool());
        QTest::qWait(20);
        QVERIFY(!stack->property("currentLayer").value<QObject *>());
    }

    const int workoutRequestsBefore = m_fitnessHost.workoutRequests();
    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot,
        "openPage",
        Q_ARG(QVariant, QStringLiteral("workouts"))));
    QCOMPARE(
        m_fitnessHost.workoutRequests(),
        workoutRequestsBefore + 1);

    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot,
        "openPage",
        Q_ARG(QVariant, QStringLiteral("powermanager"))));
    QTest::qWait(30);
    QVERIFY(stack->property("currentLayer").value<QObject *>());
    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "backToMainMenu"));
    QTest::qWait(20);
    QVERIFY(!stack->property("currentLayer").value<QObject *>());
}

void TestAdaptiveUi::batteryHistoryScrollsBelowTheProfile()
{
    for (const QString &size : {QStringLiteral("standard"), QStringLiteral("extra-large")}) {
        applyScale(size, size, QStringLiteral("DejaVu Sans"));
        QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "openPage",
                                          Q_ARG(QVariant, QStringLiteral("powermanager"))));
        auto *scroll = m_settingsRoot->findChild<QQuickItem *>(QStringLiteral("batteryManagerScroll"));
        auto *heading = m_settingsRoot->findChild<QQuickItem *>(QStringLiteral("batteryHistoryHeading"));
        auto *graph = m_settingsRoot->findChild<QQuickItem *>(QStringLiteral("batteryManagerHistoryGraph"));
        QVERIFY(scroll);
        QVERIFY(heading);
        QVERIFY(graph);
        QTRY_COMPARE_WITH_TIMEOUT(heading->width(), scroll->width(), 1500);
        QTRY_VERIFY_WITH_TIMEOUT(scroll->property("contentHeight").toReal() > scroll->height(), 1500);
        const auto initial = heading->mapRectToItem(scroll, heading->boundingRect());
        QVERIFY(initial.y() > scroll->height());
        scroll->setProperty("contentY", initial.y() - 8);
        const auto scrolled = heading->mapRectToItem(scroll, heading->boundingRect());
        QVERIFY(scroll->boundingRect().contains(scrolled));
        QVERIFY(graph->width() > 0);
        const auto chart = graph->mapRectToItem(scroll, graph->boundingRect());
        QVERIFY(chart.top() >= scrolled.bottom());
        QVERIFY(scroll->boundingRect().contains(chart));
        QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
        QTRY_VERIFY(!m_settingsRoot->findChild<QQuickItem *>(QStringLiteral("batteryManagerScroll")));
    }
}

void TestAdaptiveUi::nestedEditorsLoadAtMaximumScale()
{
    applyScale(
        QStringLiteral("extra-large"),
        QStringLiteral("extra-large"));
    const QStringList editorPaths = {
        QStringLiteral(PROFILE_EDIT_QML),
        QStringLiteral(AUTOMATION_EDIT_QML)
    };

    for (const QString &path : editorPaths) {
        QQmlComponent component(
            m_engine, QUrl::fromLocalFile(path));
        QVERIFY2(component.status() == QQmlComponent::Ready,
                 qPrintable(component.errorString()));
        QVariantMap properties = {
            {"width", 320},
            {"height", 360}
        };
        QObject *editor =
            component.createWithInitialProperties(properties);
        QVERIFY2(editor, qPrintable(component.errorString()));
        auto *item = qobject_cast<QQuickItem *>(editor);
        QVERIFY(item);
        item->setParentItem(m_settingsWindow->contentItem());
        QTest::qWait(30);
        QVERIFY(item->width() > 0);
        QVERIFY(item->height() > 0);
        delete editor;
    }
}

static void drag(QQuickWindow *window, const QPoint &from, const QPoint &to,
                 QTouchDevice *touchDevice)
{
    if (touchDevice) {
        auto touch = QTest::touchEvent(window, touchDevice, false);
        touch.press(0, from, window).commit();
        for (int step = 1; step <= 12; ++step) {
            QTest::qWait(16);
            touch.move(0, from + (to - from) * (step / 12.0), window).commit();
        }
        touch.release(0, to, window).commit();
        return;
    }

    QTest::mousePress(window, Qt::LeftButton, Qt::NoModifier, from);
    for (int step = 1; step <= 12; ++step)
        QTest::mouseMove(window, from + (to - from) * (step / 12.0), 16);
    QTest::mouseRelease(window, Qt::LeftButton, Qt::NoModifier, to);
}

void TestAdaptiveUi::actualWatchfaceHoldOnlyCommitsAfterStationaryPress_data()
{
    QTest::addColumn<bool>("touch");
    QTest::newRow("touch") << true;
    QTest::newRow("mouse") << false;
}

void TestAdaptiveUi::actualWatchfaceHoldOnlyCommitsAfterStationaryPress()
{
    QFETCH(bool, touch);
    auto *touchDevice = touch ? QTest::createTouchDevice() : nullptr;
    QQmlComponent component(m_engine);
    component.setData(R"qml(
        import QtQuick 2.9
        import "qrc:/qml" as Shell

        Shell.PanelsGrid {
            id: grid
            width: 320
            height: 360
            pressAndHoldEnabled: currentVerticalPos === 0 && currentHorizontalPos === 0
            pressAndHoldInterval: 250
            property int holdCount: 0
            property int cardHoldCount: 0
            property bool displayAmbient: false
            property bool launcherColorOverride: false
            property var launcherModel: []
            property QtObject indicator: QtObject {
                function animate() {}
                function animateFar() {}
            }
            readonly property QtObject leftIndicator: indicator
            readonly property QtObject rightIndicator: indicator
            readonly property QtObject topIndicator: indicator
            readonly property QtObject bottomIndicator: indicator

            Component { id: face; Item {} }
            Component {
                id: tile
                MouseArea {
                    pressAndHoldInterval: 425
                    onPressAndHold: grid.cardHoldCount++
                }
            }
            Component.onCompleted: {
                addPanel(0, 0, face)
                addPanel(0, 1, tile)
            }
            onPressAndHold: holdCount++
        }
    )qml", QUrl::fromLocalFile(QStringLiteral(ADAPTIVE_QML_TEST)));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> grid(
        qobject_cast<QQuickItem *>(component.create()));
    QVERIFY2(grid, qPrintable(component.errorString()));
    grid->setParentItem(m_window->contentItem());
    grid->setZ(10);

    const QPoint point(160, 180);
    if (touch) {
        auto sequence = QTest::touchEvent(m_window, touchDevice);
        sequence.press(0, point, m_window).commit();
        QTest::qWait(350);
        sequence.release(0, point, m_window).commit();
    } else {
        QTest::mousePress(
            m_window, Qt::LeftButton, Qt::NoModifier, point);
        QTest::qWait(350);
        QTest::mouseRelease(
            m_window, Qt::LeftButton, Qt::NoModifier, point);
    }
    QTRY_COMPARE(grid->property("holdCount").toInt(), 1);

    grid->setProperty("holdCount", 0);
    drag(
        m_window,
        QPoint(160, 120),
        QPoint(160, 250),
        touchDevice);
    QTest::qWait(300);
    QCOMPARE(grid->property("holdCount").toInt(), 0);

    QVERIFY(QMetaObject::invokeMethod(grid.get(), "moveTo", Q_ARG(QVariant, 0), Q_ARG(QVariant, 1)));
    if (touch) {
        auto sequence = QTest::touchEvent(m_window, touchDevice);
        sequence.press(0, point, m_window).commit();
        QTest::qWait(550);
        sequence.release(0, point, m_window).commit();
    } else {
        QTest::mousePress(m_window, Qt::LeftButton, Qt::NoModifier, point);
        QTest::qWait(550);
        QTest::mouseRelease(m_window, Qt::LeftButton, Qt::NoModifier, point);
    }
    QCOMPARE(grid->property("cardHoldCount").toInt(), 1);
    QCOMPARE(grid->property("holdCount").toInt(), 0);
}

void TestAdaptiveUi::watchfaceChooserSelectAndCancelAreExplicit()
{
    QQmlComponent component(
        m_engine,
        QUrl(QStringLiteral(
            "qrc:/qml/settings/WatchfaceChooser.qml")));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    QObject *cancelChooser =
        component.createWithInitialProperties({
            {"openingWatchface",
             QStringLiteral("file:///face-a.qml")}
        });
    QVERIFY2(cancelChooser, qPrintable(component.errorString()));
    QTRY_COMPARE(
        cancelChooser->property("watchface").toString(),
        QStringLiteral("file:///face-a.qml"));
    cancelChooser->setProperty(
        "watchface", QStringLiteral("file:///unsaved-face.qml"));
    QVERIFY(QMetaObject::invokeMethod(cancelChooser, "cancel"));
    QCOMPARE(
        cancelChooser->property("watchface").toString(),
        QStringLiteral("file:///face-a.qml"));
    delete cancelChooser;

    QObject *selectChooser =
        component.createWithInitialProperties({
            {"openingWatchface",
             QStringLiteral("file:///face-a.qml")}
        });
    QVERIFY2(selectChooser, qPrintable(component.errorString()));
    auto *previews = selectChooser->findChild<QQuickItem *>(QStringLiteral("watchfacePreviewGrid"));
    QVERIFY(previews);
    QVERIFY(previews->clip());
    const int selectedSignal = selectChooser->metaObject()
        ->indexOfSignal("selected(QString)");
    QVERIFY(selectedSignal >= 0);
    QSignalSpy selectedSpy(
        selectChooser,
        selectChooser->metaObject()->method(selectedSignal));
    QVERIFY(selectedSpy.isValid());
    QVERIFY(QMetaObject::invokeMethod(
        selectChooser,
        "selectWatchface",
        Q_ARG(QVariant,
              QStringLiteral("file:///face-b.qml"))));
    QTRY_COMPARE(
        selectChooser->property("watchface").toString(),
        QStringLiteral("file:///face-b.qml"));
    QCOMPARE(selectedSpy.count(), 1);
    QCOMPARE(
        selectedSpy.first().at(0).toString(),
        QStringLiteral("file:///face-b.qml"));
    delete selectChooser;
}

void TestAdaptiveUi::actualGlanceSwipeReturnsToWatchFaceFromBeginning_data()
{
    QTest::addColumn<bool>("touch");
    QTest::newRow("touch") << true;
    QTest::newRow("mouse") << false;
}

void TestAdaptiveUi::actualGlanceSwipeReturnsToWatchFaceFromBeginning()
{
    QFETCH(bool, touch);
    auto *touchDevice = touch ? QTest::createTouchDevice() : nullptr;
    QQmlComponent component(m_engine);
    component.setData(R"qml(
        import QtQuick 2.9
        import "qrc:/qml" as Shell

        Shell.PanelsGrid {
            id: grid
            width: 320
            height: 360
            property bool displayAmbient: false
            property bool launcherColorOverride: false
            property var launcherModel: []
            property QtObject indicator: QtObject {
                function animate() {}
                function animateFar() {}
            }
            readonly property QtObject leftIndicator: indicator
            readonly property QtObject rightIndicator: indicator
            readonly property QtObject topIndicator: indicator
            readonly property QtObject bottomIndicator: indicator
            property var tilePanel

            Component { id: face; Item {} }
            Component {
                id: tiles
                Loader {
                    property bool forbidTop: false
                    property bool forbidBottom: false
                    property bool forbidLeft: false
                    property bool forbidRight: false
                    property bool toTopAllowed: true
                    property bool toBottomAllowed: true
                    property bool toLeftAllowed: true
                    property bool toRightAllowed: true
                    source: "../src/applauncher/006-glances.qml"
                }
            }
            Component.onCompleted: {
                addPanel(0, 0, face)
                tilePanel = addPanel(0, 1, tiles)
            }
        }
    )qml", QUrl::fromLocalFile(QStringLiteral(ADAPTIVE_QML_TEST)));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> grid(qobject_cast<QQuickItem *>(component.create()));
    QVERIFY2(grid, qPrintable(component.errorString()));
    grid->setParentItem(m_window->contentItem());
    grid->setZ(10);
    auto *tilePanel = grid->property("tilePanel").value<QObject *>();
    QVERIFY(tilePanel);
    QTRY_VERIFY(tilePanel->property("item").value<QObject *>());
    auto *list = tilePanel->property("item").value<QObject *>();

    drag(m_window, QPoint(160, 280), QPoint(160, 90), touchDevice);
    QTRY_COMPARE(grid->property("currentVerticalPos").toInt(), 1);
    QTRY_COMPARE(grid->property("contentY").toReal(), -720.0);
    QTRY_VERIFY(list->property("atYBeginning").toBool());
    QVERIFY(grid->property("toBottomAllowed").toBool());

    const qreal beginning = list->property("originY").toReal();
    drag(m_window, QPoint(160, 280), QPoint(160, 90), touchDevice);
    QTRY_VERIFY(list->property("contentY").toReal() > beginning + 100);
    QTRY_VERIFY(!list->property("moving").toBool());
    QTRY_VERIFY(!list->property("atYBeginning").toBool());
    QVERIFY(!grid->property("toBottomAllowed").toBool());
    drag(m_window, QPoint(160, 120), QPoint(160, 195), touchDevice);
    QCOMPARE(grid->property("currentVerticalPos").toInt(), 1);
    QTRY_VERIFY(!list->property("moving").toBool());

    if (touch) {
        QQmlComponent overlay(m_engine, QUrl(QStringLiteral("qrc:/qml/SettingsPanel.qml")));
        QVERIFY2(overlay.isReady(), qPrintable(overlay.errorString()));
        const std::unique_ptr<QQuickItem> panel(qobject_cast<QQuickItem *>(overlay.create()));
        QVERIFY2(panel, qPrintable(overlay.errorString()));
        panel->setParentItem(m_window->contentItem());
        panel->setZ(11);
        const qreal listPosition = list->property("contentY").toReal();
        emit m_glanceRegistry.glanceActivationRequested({{"id", "sleep"}, {"pageId", "sleep-overview"}});
        QTRY_VERIFY(panel->findChild<QObject *>(QStringLiteral("mockFitnessView")));
        QVERIFY(QMetaObject::invokeMethod(panel.get(), "goBack"));
        QVERIFY(!panel->property("active").toBool());
        QCOMPARE(grid->property("currentVerticalPos").toInt(), 1);
        QCOMPARE(list->property("contentY").toReal(), listPosition);
    }

    for (int attempt = 0; attempt < 5 && !list->property("atYBeginning").toBool(); ++attempt) {
        drag(m_window, QPoint(160, 75), QPoint(160, 290), touchDevice);
        QTRY_VERIFY(!list->property("moving").toBool());
        QCOMPARE(grid->property("currentVerticalPos").toInt(), 1);
    }
    QTRY_VERIFY(list->property("atYBeginning").toBool());
    QVERIFY(grid->property("toBottomAllowed").toBool());
    drag(m_window, QPoint(160, 110), QPoint(160, 290), touchDevice);
    QTRY_COMPARE(grid->property("currentVerticalPos").toInt(), 0);
    QTRY_COMPARE(grid->property("contentY").toReal(), -360.0);
}

void TestAdaptiveUi::glanceOpensFullDetailAndBackRespectsOrigin()
{
    QQmlComponent component(m_engine, QUrl(QStringLiteral("qrc:/qml/SettingsPanel.qml")));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> panel(qobject_cast<QQuickItem *>(component.create()));
    QVERIFY2(panel, qPrintable(component.errorString()));
    panel->setParentItem(m_settingsWindow->contentItem());
    panel->setZ(10);

    const QVariantMap published = {{"id", "training-readiness"}, {"pageId", "readiness"}};
    emit m_glanceRegistry.glanceActivationRequested(published);
    QTRY_VERIFY(panel->property("directWorkoutsActive").toBool());
    QVERIFY(!panel->property("workoutsFromSettings").toBool());
    QTRY_VERIFY(panel->findChild<QObject *>(QStringLiteral("mockFitnessView")));
    QPointer<QObject> fitness = panel->findChild<QObject *>(QStringLiteral("mockFitnessView"));
    QTRY_COMPARE(fitness->property("pageId").toString(), QStringLiteral("readiness"));
    QVERIFY(fitness->property("returnToHost").toBool());
    QVERIFY(QMetaObject::invokeMethod(fitness.data(), "glanceBackRequested"));
    QTRY_VERIFY(!panel->property("active").toBool());
    QVERIFY(m_fitnessHost.activeGlance().isEmpty());
    QTRY_VERIFY(fitness.isNull());

    emit m_glanceRegistry.glanceActivationRequested({{"glanceId", "heart-rate"}, {"pageId", "body-metrics"}});
    QTRY_VERIFY(panel->findChild<QObject *>(QStringLiteral("mockFitnessView")));
    fitness = panel->findChild<QObject *>(QStringLiteral("mockFitnessView"));
    QTRY_COMPARE(fitness->property("pageId").toString(), QStringLiteral("heart-rate-history"));
    emit m_glanceRegistry.glanceActivationRequested({{"id", "steps"}});
    QTRY_COMPARE(fitness->property("pageId").toString(), QStringLiteral("steps-history"));
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "goBack"));
    QVERIFY(!panel->property("active").toBool());
    QTRY_VERIFY(fitness.isNull());

    emit m_glanceRegistry.glanceActivationRequested(published);
    QTRY_VERIFY(panel->property("directWorkoutsActive").toBool());
    // The compositor routes a right swipe through this same back handler.
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "goBack"));
    QVERIFY(!panel->property("active").toBool());
    QVERIFY(!panel->findChild<QObject *>(QStringLiteral("settingsRootList")));

    QVERIFY(QMetaObject::invokeMethod(panel.get(), "show"));
    QTRY_VERIFY(panel->findChild<QObject *>(QStringLiteral("settingsRootList")));
    m_fitnessHost.requestWorkoutsPage();
    QTRY_VERIFY(panel->property("workoutsFromSettings").toBool());
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "goBack"));
    QVERIFY(!panel->property("directWorkoutsActive").toBool());
    QVERIFY(panel->property("active").toBool());
    QVERIFY(panel->findChild<QObject *>(QStringLiteral("settingsRootList")));
}

void registerAdaptiveTypes()
{
    qmlRegisterType<GestureFilterArea>(
        "org.bolide.launcher", 1, 0, "GestureFilterArea");
    qmlRegisterType<MockConfigurationValue>(
        "Nemo.Configuration", 1, 0, "ConfigurationValue");
    qmlRegisterSingletonType<MockDBus>(
        "Nemo.DBus", 2, 0, "DBus",
        [](QQmlEngine *, QJSEngine *) {
            return static_cast<QObject *>(new MockDBus);
        });
    qmlRegisterType<MockDBusInterface>(
        "Nemo.DBus", 2, 0, "DBusInterface");
    qmlRegisterType<MockDisplaySettings>(
        "org.nemomobile.systemsettings", 1, 0, "DisplaySettings");
    qmlRegisterType<MockDateTimeSettings>(
        "org.nemomobile.systemsettings", 1, 0, "DateTimeSettings");
    qmlRegisterType<MockLanguageModel>(
        "org.nemomobile.systemsettings", 1, 0, "LanguageModel");
    qmlRegisterType<MockBluetoothStatus>(
        "org.asteroid.controls", 1, 0, "BluetoothStatus");
    qmlRegisterType<MockAboutSettings>(
        "org.nemomobile.systemsettings", 1, 0, "AboutSettings");
    qmlRegisterType<MockDiskUsage>(
        "org.nemomobile.systemsettings", 1, 0, "DiskUsage");
    qmlRegisterSingletonType<MockDeviceSpecs>(
        "org.asteroid.utils", 1, 0, "DeviceSpecs",
        [](QQmlEngine *, QJSEngine *) {
            if (!s_deviceSpecs)
                s_deviceSpecs = new MockDeviceSpecs;
            QQmlEngine::setObjectOwnership(
                s_deviceSpecs, QQmlEngine::CppOwnership);
            return static_cast<QObject *>(s_deviceSpecs);
        });
    qmlRegisterType<FontCatalog>(
        "org.bolide.settings", 1, 0, "FontCatalog");
    qmlRegisterType<MockSysInfo>(
        "org.bolide.settings", 1, 0, "SysInfo");
    qmlRegisterType<MockVolumeControl>(
        "org.bolide.settings", 1, 0, "VolumeControl");
    qmlRegisterType<MockWallClock>(
        "Nemo.Time", 1, 0, "WallClock");
    qmlRegisterSingletonType<MockFileInfo>(
        "org.asteroid.utils", 1, 0, "FileInfo",
        [](QQmlEngine *, QJSEngine *) {
            return static_cast<QObject *>(new MockFileInfo);
        });
    qmlRegisterSingletonType(
        QUrl::fromLocalFile(QStringLiteral(UI_SCALE_QML)),
        "org.bolide.ui", 1, 0, "UiScale");
    qmlRegisterSingletonType(
        QUrl::fromLocalFile(QStringLiteral(THEME_QML)),
        "org.bolide.theme", 1, 0, "Theme");
}

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    registerAdaptiveTypes();
    TestAdaptiveUi test;
    return QTest::qExec(&test, argc, argv);
}

#include "tst_adaptiveui.moc"
