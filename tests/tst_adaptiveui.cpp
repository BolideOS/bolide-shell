#include <QGuiApplication>
#include <QAbstractListModel>
#include <QDateTime>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJSValue>
#include <QObject>
#include <QPointer>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QScopeGuard>
#include <QtQml>
#include <QtTest>
#include <QTemporaryDir>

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
    explicit MockConfigurationValue(QObject *parent = nullptr) : QObject(parent)
    {
        s_instances.append(this);
    }
    ~MockConfigurationValue() override { s_instances.removeOne(this); }

    QString key() const { return m_key; }
    void setKey(const QString &key)
    {
        if (m_key != key) {
            m_key = key;
            emit keyChanged();
            emit valueChanged();
        }
    }

    QVariant defaultValue() const { return m_default; }
    void setDefaultValue(const QVariant &value)
    {
        if (m_default != value) {
            m_default = value;
            emit defaultValueChanged();
            if (!m_value.isValid() && !s_values.contains(m_key))
                emit valueChanged();
        }
    }

    QVariant value() const
    {
        return s_values.contains(m_key) ? s_values.value(m_key)
            : (m_value.isValid() ? m_value : m_default);
    }
    void setValue(const QVariant &value)
    {
        if (this->value() == value)
            return;
        if (m_key.isEmpty()) {
            m_value = value;
            emit valueChanged();
        } else {
            s_values.insert(m_key, value);
            const auto instances = s_instances;
            for (auto *instance : instances) {
                if (s_instances.contains(instance) && instance->key() == m_key)
                    emit instance->valueChanged();
            }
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
    inline static QHash<QString, QVariant> s_values;
    inline static QList<MockConfigurationValue *> s_instances;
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
        const QString &method, const QVariantList & = {},
        const QJSValue &success = {}, const QJSValue &failure = {})
    {
        m_methods.append(method);
        if (method == QLatin1String("GetHealthSummary")) {
            m_healthSuccess = success;
            m_healthFailure = failure;
        }
    }
    QStringList methods() const { return m_methods; }
    void replyHealth(const QString &json, bool success = true)
    {
        QJSValue callback = success ? m_healthSuccess : m_healthFailure;
        m_healthSuccess = {};
        m_healthFailure = {};
        if (callback.isCallable())
            callback.call({QJSValue(json)});
    }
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
    QStringList m_methods;
    QJSValue m_healthSuccess;
    QJSValue m_healthFailure;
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
    Q_PROPERTY(QDateTime time READ time WRITE setTime NOTIFY timeChanged)
    Q_PROPERTY(int updateFrequency READ updateFrequency
                   WRITE setUpdateFrequency NOTIFY updateFrequencyChanged)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)

public:
    enum UpdateFrequency { Second = 0, Minute = 1, Day = 2 };
    Q_ENUM(UpdateFrequency)

    QDateTime time() const
    {
        return m_time;
    }
    void setTime(const QDateTime &time)
    {
        if (m_time != time) {
            m_time = time;
            emit timeChanged();
        }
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
    void timeChanged();
    void updateFrequencyChanged();
    void enabledChanged();

private:
    QDateTime m_time = QDateTime::currentDateTime();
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

static QQuickItem *findVisualItem(QQuickItem *root, const QString &name)
{
    if (root->objectName() == name)
        return root;
    for (auto *child : root->childItems()) {
        if (auto *item = findVisualItem(child, name))
            return item;
    }
    return nullptr;
}

static void collectNamedItems(
    QQuickItem *item, const QString &name, QList<QQuickItem *> *found)
{
    if (!item)
        return;
    if (item->objectName() == name)
        found->append(item);
    for (QQuickItem *child : item->childItems())
        collectNamedItems(child, name, found);
}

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
    int preloadCount() const { return m_preloadCount; }
    int glanceRefreshCount() const { return m_glanceRefreshCount; }

    Q_INVOKABLE void requestWorkoutsPage()
    {
        closeGlance();
        ++m_workoutRequests;
        emit workoutRequestsChanged();
        emit workoutsPageRequested();
    }
    Q_INVOKABLE void preload()
    {
        ++m_preloadCount;
        if (!m_ready) {
            m_ready = true;
            emit readyChanged();
        }
    }
    Q_INVOKABLE void setDisplayOn(bool) {}
    Q_INVOKABLE void setViewActive(bool) {}
    Q_INVOKABLE void markWorkoutsViewReady() {}
    Q_INVOKABLE void refreshGlances()
    {
        ++m_glanceRefreshCount;
        preload();
    }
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
    int m_preloadCount = 0;
    QVariantMap m_activeGlance;
    int m_workoutRequests = 0;
    int m_glanceRefreshCount = 0;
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

static QStringList s_launchedApps;

// One object stands in for a launcher item, a notification, an agenda
// occurrence and an agenda event: the glance sources read plain properties.
class MockRecord : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString filePath MEMBER filePath CONSTANT)
    Q_PROPERTY(QString title MEMBER title CONSTANT)
    Q_PROPERTY(QString iconId MEMBER iconId CONSTANT)
    Q_PROPERTY(QString appName MEMBER appName CONSTANT)
    Q_PROPERTY(QString appIcon MEMBER appIcon CONSTANT)
    Q_PROPERTY(QString summary MEMBER summary CONSTANT)
    Q_PROPERTY(QString icon MEMBER icon CONSTANT)
    Q_PROPERTY(QString displayLabel MEMBER displayLabel CONSTANT)
    Q_PROPERTY(QString uniqueId MEMBER uniqueId CONSTANT)
    Q_PROPERTY(bool allDay MEMBER allDay CONSTANT)
    Q_PROPERTY(QDateTime startTime MEMBER startTime CONSTANT)
    Q_PROPERTY(QDateTime endTime MEMBER endTime CONSTANT)

public:
    explicit MockRecord(const QVariantMap &values, QObject *parent = nullptr)
        : QObject(parent)
        , filePath(values.value("filePath").toString())
        , title(values.value("title").toString())
        , iconId(values.value("iconId").toString())
        , appName(values.value("appName").toString())
        , appIcon(values.value("appIcon").toString())
        , summary(values.value("summary").toString())
        , icon(values.value("icon").toString())
        , displayLabel(values.value("displayLabel").toString())
        , uniqueId(values.value("uniqueId").toString())
        , allDay(values.value("allDay").toBool())
        , startTime(values.value("startTime").toDateTime())
        , endTime(values.value("endTime").toDateTime())
    {
    }

    QString filePath, title, iconId, appName, appIcon, summary, icon;
    Q_INVOKABLE bool launchApplication()
    {
        s_launchedApps.append(filePath);
        return true;
    }

    QString displayLabel, uniqueId;
    bool allDay = false;
    QDateTime startTime, endTime;
};

// The lipstick list models keep an item count and hand out their items.
class MockObjectModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(int itemCount READ itemCount NOTIFY itemCountChanged)

public:
    using QAbstractListModel::QAbstractListModel;

    int itemCount() const { return m_items.size(); }
    int rowCount(const QModelIndex &parent = {}) const override
    {
        return parent.isValid() ? 0 : m_items.size();
    }
    QVariant data(const QModelIndex &, int) const override { return {}; }
    Q_INVOKABLE QObject *get(int index) const
    {
        return m_items.value(index);
    }

    void setRecords(const QList<QVariantMap> &records)
    {
        beginResetModel();
        qDeleteAll(m_items);
        m_items.clear();
        for (const auto &record : records)
            m_items.append(new MockRecord(record, this));
        endResetModel();
        emit itemCountChanged();
    }

signals:
    void itemAdded(QObject *item);
    void itemRemoved(QObject *item);
    void itemCountChanged();

private:
    QList<MockRecord *> m_items;
};

static QList<QVariantMap> s_launcherRecords;
static QList<QVariantMap> s_notificationRecords;
static QList<QVariantMap> s_agendaRecords;
static int s_sourceLoads = 0;

class MockLauncherModel : public MockObjectModel
{
    Q_OBJECT

public:
    explicit MockLauncherModel(QObject *parent = nullptr)
        : MockObjectModel(parent)
    {
        ++s_sourceLoads;
        setRecords(s_launcherRecords);
    }
};

class MockNotificationListModel : public MockObjectModel
{
    Q_OBJECT

public:
    explicit MockNotificationListModel(QObject *parent = nullptr)
        : MockObjectModel(parent)
    {
        ++s_sourceLoads;
        setRecords(s_notificationRecords);
    }
};

class MockAgendaModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(QDateTime startDate MEMBER m_startDate)
    Q_PROPERTY(QDateTime endDate MEMBER m_endDate)
    Q_PROPERTY(int count READ count CONSTANT)

public:
    explicit MockAgendaModel(QObject *parent = nullptr)
        : QAbstractListModel(parent)
    {
        ++s_sourceLoads;
        for (const auto &record : s_agendaRecords)
            m_items.append(new MockRecord(record, this));
    }

    int count() const { return m_items.size(); }
    QHash<int, QByteArray> roleNames() const override
    {
        return {{Qt::UserRole, "occurrence"}, {Qt::UserRole + 1, "event"}};
    }
    int rowCount(const QModelIndex &parent = {}) const override
    {
        return parent.isValid() ? 0 : m_items.size();
    }
    QVariant data(const QModelIndex &index, int) const override
    {
        // The same record answers as the occurrence and as the event.
        return index.isValid()
            ? QVariant::fromValue(static_cast<QObject *>(
                  m_items.at(index.row())))
            : QVariant();
    }

private:
    QDateTime m_startDate, m_endDate;
    QList<MockRecord *> m_items;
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
    void settingsRootSurvivesDisplayOffWithoutFitnessPreload();
    void menuRowsGrowAndWrapAtExtraLarge();
    void glanceCardUsesReadableRolesAtStandardSize();
    void longGlanceCardGrowsAtExtraLarge();
    void everyGlanceLayoutFitsAtEveryScale_data();
    void everyGlanceLayoutFitsAtEveryScale();
    void displayPreferencesScrollAndUpdateImmediately();
    void roundAndRtlLayoutsStayInsideViewport();
    void authoritativeControlsKeepBindings();
    void wallpaperPolicyNormalizesLegacyAndSolidSources();
    void wallpaperPageCanPersistSolidColors();
    void standaloneWallpaperConsumersLoad();
    void everySettingsRouteLoadsAndReopens();
    void glancesPageEditsTheSameKeysAsTheGlanceList();
    void glanceListLoadsSourcesLazilyAndOpensTheEditor();
    void calendarGlanceTapLaunchesTheShippedCalendar();
    void todayTapsOpenTheCalendar();
    void calendarPageEditsTheAppKeys();
    void settingsMenuOpensByPointer_data();
    void settingsMenuOpensByPointer();
    void batteryHistoryScrollsBelowTheProfile();
    void settingsTextStaysInsideTheViewportAtShellScale();
    void nestedEditorsLoadAtMaximumScale();
    void actualWatchfaceHoldOnlyCommitsAfterStationaryPress_data();
    void actualWatchfaceHoldOnlyCommitsAfterStationaryPress();
    void watchfaceChooserSelectAndCancelAreExplicit();
    void strideFaceReadsOnlyTodaysStepsWhileAwake();
    void strideFaceLayouts_data();
    void strideFaceLayouts();
    void strideFaceLoadsInTheCanonicalPickerWithoutHealthRequests();
    void strideBackgroundSettingsUseAnIndependentPreference();
    void bundledStrideBackgroundsCanBeSelected_data();
    void bundledStrideBackgroundsCanBeSelected();
    void minuteWatchfacesLoad_data();
    void minuteWatchfacesLoad();
    void actualGlanceSwipeReturnsToWatchFaceFromBeginning_data();
    void actualGlanceSwipeReturnsToWatchFaceFromBeginning();
    void glanceOpensFullDetailAndBackRespectsOrigin();
    void glanceOpensFitnessDirectlyOnTheRequestedPage();
    void settingsDeepLinkNeverShowsTheRootMenuWhileLoading();
    void settingsDeepLinkKeepsBackNavigationAndFallsBackToTheMenu();

private:
    void applyScale(
        const QString &text,
        const QString &control,
        const QString &family = {});
    QString readString(const char *method) const;
    QQuickItem *findItem(const char *name) const;
    QQuickItem *createGlanceCard(
        const QVariantMap &glance, qreal width, qreal height);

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
    // The weather face imports QtSensors but does not instantiate any sensor.
    qmlRegisterModule("QtSensors", 5, 11);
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

void TestAdaptiveUi::settingsRootSurvivesDisplayOffWithoutFitnessPreload()
{
    QQmlComponent component(
        m_engine, QUrl(QStringLiteral("qrc:/qml/SettingsPanel.qml")));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    QScopedPointer<QQuickItem> panel(
        qobject_cast<QQuickItem *>(component.create()));
    QVERIFY2(panel, qPrintable(component.errorString()));
    panel->setParentItem(m_settingsWindow->contentItem());
    panel->setProperty("displayOn", true);

    const int preloadCount = m_fitnessHost.preloadCount();
    QVERIFY(QMetaObject::invokeMethod(panel.data(), "show"));
    QTRY_VERIFY(panel->findChild<QQuickItem *>(
        QStringLiteral("settingsRootList")));
    QTRY_COMPARE(m_fitnessHost.preloadCount(), preloadCount);
    auto *settingsRoot = panel->findChild<QQuickItem *>(
        QStringLiteral("settingsRootList"));
    QVERIFY(settingsRoot);

    QVERIFY(QMetaObject::invokeMethod(panel.data(), "suspend"));
    QVERIFY(!panel->property("active").toBool());
    QTRY_VERIFY(
        panel->property("settingsBackgroundSuspended").toBool());
    QCOMPARE(panel->findChild<QQuickItem *>(
        QStringLiteral("settingsRootList")), settingsRoot);

    panel->setProperty("displayOn", true);
    QVERIFY(QMetaObject::invokeMethod(panel.data(), "show"));
    QVERIFY(panel->property("settingsBackgroundSuspended").toBool());
    QTRY_VERIFY_WITH_TIMEOUT(
        !panel->property("settingsBackgroundSuspended").toBool(),
        1000);
    QCOMPARE(panel->findChild<QQuickItem *>(
        QStringLiteral("settingsRootList")), settingsRoot);
    QCOMPARE(m_fitnessHost.preloadCount(), preloadCount);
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

// A card of the glance list as GlanceData.cardModel() builds it.
static QVariantMap sampleGlance(
    const QString &title, const QString &left, const QString &right)
{
    const QVariantMap segment = {
        {"from", 0.0}, {"to", 0.5}, {"color", "green"}, {"thick", true}};
    const QVariantMap rest = {
        {"from", 0.5}, {"to", 1.0}, {"color", "grey"}, {"thick", false}};
    const QVariantMap bar = {
        {"track", false}, {"gaps", true}, {"marker", 0.5},
        {"segments", QVariantList{segment, rest}}};
    return {
        {"id", "readiness"}, {"title", title}, {"icon", "ios-pulse"},
        {"accent", "readiness"}, {"layout", "scale"}, {"noData", false},
        {"bar", bar}, {"textLeft", left}, {"textRight", right},
        {"items", QVariantList()}};
}

QQuickItem *TestAdaptiveUi::createGlanceCard(
    const QVariantMap &glance, qreal width, qreal height)
{
    QQmlComponent component(
        m_engine, QUrl(QStringLiteral("qrc:/qml/GlanceCard.qml")));
    if (!component.isReady()) {
        qWarning() << component.errorString();
        return nullptr;
    }
    auto *card = qobject_cast<QQuickItem *>(component.create());
    if (!card)
        return nullptr;
    // Column positioners lay out on polish, which needs a window.
    card->setParentItem(m_window->contentItem());
    card->setWidth(width);
    card->setProperty("safeInset", width * 0.07);
    card->setProperty("glance", glance);
    auto *content = card->findChild<QQuickItem *>(
        QStringLiteral("glanceCardContent"));
    if (content)
        QTest::qWaitFor([content] { return content->height() > 0; }, 2000);
    card->setHeight(height > 0 ? height
                               : card->property("preferredHeight").toReal());
    return card;
}

// Every visible text of the card lies inside it, and the content fits.
static void verifyCardContentInside(QQuickItem *card)
{
    const QRectF bounds = card->boundingRect();
    for (const char *name : {"glanceCardName", "glanceCardLeft",
                             "glanceCardRight", "glanceCardBar",
                             "glanceCardItems"}) {
        auto *item = card->findChild<QQuickItem *>(QString::fromLatin1(name));
        QVERIFY2(item, name);
        if (!item->isVisible() || item->width() <= 0 || item->height() <= 0)
            continue;
        const QRectF mapped = item->mapRectToItem(card, item->boundingRect());
        QVERIFY2(bounds.adjusted(-0.5, -0.5, 0.5, 0.5).contains(mapped),
                 qPrintable(QStringLiteral("%1 [%2,%3 %4x%5] not inside [%6x%7]")
                                .arg(QLatin1String(name))
                                .arg(mapped.x()).arg(mapped.y())
                                .arg(mapped.width()).arg(mapped.height())
                                .arg(bounds.width()).arg(bounds.height())));
    }
    auto *content = card->findChild<QQuickItem *>(
        QStringLiteral("glanceCardContent"));
    QVERIFY(content);
    QVERIFY(content->y() >= -0.5);
    QVERIFY(content->y() + content->height() <= card->height() + 0.5);
}

void TestAdaptiveUi::glanceCardUsesReadableRolesAtStandardSize()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    const QScopedPointer<QQuickItem> card(createGlanceCard(
        sampleGlance(QStringLiteral("Readiness"),
                     QStringLiteral("Ready to train"),
                     QStringLiteral("82")),
        320, 120));
    QVERIFY(card);

    // Three cards of this height fill the 360 px screen.
    QVERIFY(card->property("preferredHeight").toReal() <= 120);

    const auto readable = [&card](const char *name, int minPixelSize) {
        auto *label = card->findChild<QQuickItem *>(QString::fromLatin1(name));
        QVERIFY2(label, name);
        QVERIFY2(label->isVisible(), name);
        QVERIFY2(label->property("font").value<QFont>().pixelSize()
                     >= minPixelSize, name);
        QVERIFY2(!label->property("truncated").toBool(),
                 qPrintable(QStringLiteral("%1 truncated: width %2 implicit %3 text %4")
                                .arg(QLatin1String(name))
                                .arg(label->width())
                                .arg(label->implicitWidth())
                                .arg(label->property("text").toString())));
    };
    readable("glanceCardName", 24);
    readable("glanceCardLeft", 22);
    readable("glanceCardRight", 22);
    verifyCardContentInside(card.data());

    // The graph is a thin line with a notch on the active segment.
    auto *bar = card->findChild<QQuickItem *>(QStringLiteral("glanceCardBar"));
    QVERIFY(bar && bar->isVisible());
    QVERIFY(bar->findChild<QQuickItem *>(QStringLiteral("glanceBarNotch")));
    // Repeater delegates are visual children only, so walk the item tree.
    QList<QQuickItem *> segments;
    collectNamedItems(bar, QStringLiteral("glanceBarSegment"), &segments);
    QCOMPARE(segments.size(), 2);
}

void TestAdaptiveUi::longGlanceCardGrowsAtExtraLarge()
{
    const QVariantMap glance = sampleGlance(
        QStringLiteral("Training Readiness"),
        QStringLiteral("Awaiting another measurement"),
        QStringLiteral("82"));

    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    const QScopedPointer<QQuickItem> standard(
        createGlanceCard(glance, 230, 0));
    QVERIFY(standard);
    const qreal standardHeight =
        standard->property("preferredHeight").toReal();

    applyScale(QStringLiteral("extra-large"), QStringLiteral("extra-large"),
               QStringLiteral("DejaVu Sans"));
    const QScopedPointer<QQuickItem> large(createGlanceCard(glance, 230, 0));
    QVERIFY(large);
    QTRY_VERIFY_WITH_TIMEOUT(
        large->property("preferredHeight").toReal() > standardHeight, 3000);
    // The card is as tall as its content needs: nothing is clipped.
    large->setHeight(large->property("preferredHeight").toReal());
    verifyCardContentInside(large.data());
    auto *left = large->findChild<QQuickItem *>(
        QStringLiteral("glanceCardLeft"));
    QVERIFY(left);
    QVERIFY(left->property("lineCount").toInt() > 1);
    QVERIFY(!left->property("truncated").toBool());
}

void TestAdaptiveUi::everyGlanceLayoutFitsAtEveryScale_data()
{
    QTest::addColumn<QString>("text");
    QTest::addColumn<bool>("withData");
    for (const QString &scale : {QStringLiteral("standard"),
                                 QStringLiteral("extra-large")}) {
        QTest::newRow(qPrintable(scale + " with data")) << scale << true;
        QTest::newRow(qPrintable(scale + " without data")) << scale << false;
    }
}

void TestAdaptiveUi::everyGlanceLayoutFitsAtEveryScale()
{
    QFETCH(QString, text);
    QFETCH(bool, withData);
    applyScale(text, text,
               text == QStringLiteral("standard")
                   ? QString() : QStringLiteral("DejaVu Sans"));

    // Real card models of every catalogue glance, an app and the Edit row.
    QQmlComponent component(m_engine);
    component.setData(R"qml(
        import QtQuick 2.9
        import "qrc:/qml/GlanceCatalog.js" as Catalog
        import "qrc:/qml/GlanceData.js" as Data
        Item {
            readonly property var apps: [{
                "id": "app:stopwatch.desktop", "title": "Stopwatch",
                "icon": "ios-stopwatch-outline", "filePath": "/a/stopwatch.desktop"
            }]
            readonly property var record: ({
                "value": "6500", "unit": "", "goal": 10000,
                "progress": 0.65, "label": "Good", "available": true,
                "metric": 55, "hasBaseline": true, "score": 82,
                "durationMinutes": 430,
                "barSegments": [
                    { "stage": "deep", "width": 60 },
                    { "stage": "light", "width": 200 },
                    { "stage": "rem", "width": 90 },
                    { "stage": "awake", "width": 20 }],
                "items": [
                    { "icon": "ios-run", "since": 1000 },
                    { "icon": "ios-moon", "value": "7h 10m" }]
            })
            function patchFor(source) {
                if (source === "calendar")
                    return { "state": "ready", "events": [
                        { "start": 1000, "end": 4600000, "title": "Weekly planning meeting" }] }
                if (source === "notifications")
                    return { "state": "ready", "counts": [
                        { "app": "Mail", "icon": "ios-mail", "count": 4 },
                        { "app": "Messages", "icon": "ios-chatbubbles", "count": 120 },
                        { "app": "Chat", "icon": "ios-chatbubble", "count": 2 }] }
                if (source === "weather")
                    return { "state": "ready", "id": 800, "minK": 280, "maxK": 292 }
                return null
            }
            function models(withData) {
                var ids = Catalog.ids.concat(["app:stopwatch.desktop", "edit"])
                var out = []
                for (var i = 0; i < ids.length; i++) {
                    var entry = Catalog.entry(ids[i], apps)
                    out.push(Data.cardModel(
                        entry,
                        withData && entry.source === "fitness" ? record : null,
                        withData ? patchFor(entry.source) : null,
                        { "now": 1000000, "use12h": false, "fahrenheit": false }))
                }
                return out
            }
        }
    )qml", QUrl::fromLocalFile(QStringLiteral(ADAPTIVE_QML_TEST)));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const QScopedPointer<QObject> host(component.create());
    QVERIFY2(host, qPrintable(component.errorString()));
    QVariant result;
    QVERIFY(QMetaObject::invokeMethod(
        host.data(), "models", Q_RETURN_ARG(QVariant, result),
        Q_ARG(QVariant, withData)));
    const QVariantList models = result.toList();
    QVERIFY(models.size() >= 24);

    for (const QVariant &model : models) {
        const QVariantMap glance = model.toMap();
        const QString id = glance.value("id").toString();
        const QScopedPointer<QQuickItem> card(
            createGlanceCard(glance, 320, 0));
        QVERIFY2(card, qPrintable(id));
        QVERIFY2(!glance.value("title").toString().isEmpty(), qPrintable(id));
        verifyCardContentInside(card.data());
        if (QTest::currentTestFailed())
            QFAIL(qPrintable(id));
        auto *name = card->findChild<QQuickItem *>(
            QStringLiteral("glanceCardName"));
        QVERIFY2(name && !name->property("truncated").toBool(), qPrintable(id));
        // The name stays within its two lines at every size.
        QVERIFY2(name->property("lineCount").toInt() <= 2, qPrintable(id));
        // Graph-less cards are shorter than the graph cards.
        const bool hasBar = card->findChild<QQuickItem *>(
            QStringLiteral("glanceCardBar"))->isVisible();
        QCOMPARE(hasBar, glance.value("bar").type() == QVariant::Map);
    }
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

void TestAdaptiveUi::wallpaperPolicyNormalizesLegacyAndSolidSources()
{
    QVariant normalized;
    QVERIFY(QMetaObject::invokeMethod(
        m_root, "normalizedWallpaper",
        Q_RETURN_ARG(QVariant, normalized),
        Q_ARG(QVariant, QStringLiteral(
            "file:///usr/share/bolide-launcher/wallpapers/full/"
            "000-flatmesh.qml"))));
    QCOMPARE(normalized.toString(), QStringLiteral(
        "file:///usr/share/bolide-shell/wallpapers/full/"
        "000-flatmesh.qml"));

    QVERIFY(QMetaObject::invokeMethod(
        m_root, "normalizedWallpaper",
        Q_RETURN_ARG(QVariant, normalized),
        Q_ARG(QVariant, QStringLiteral(
            "file:///usr/share/asteroid-launcher/wallpapers/full/"
            "002-pulse-gradient.qml"))));
    QCOMPARE(normalized.toString(), QStringLiteral(
        "file:///usr/share/bolide-shell/wallpapers/full/"
        "002-pulse-gradient.qml"));
    QVariant bundled;
    QVERIFY(QMetaObject::invokeMethod(
        m_root, "bundledWallpaper",
        Q_RETURN_ARG(QVariant, bundled),
        Q_ARG(QVariant, normalized)));
    QVERIFY(bundled.toBool());

    QVERIFY(QMetaObject::invokeMethod(
        m_root, "normalizedWallpaper",
        Q_RETURN_ARG(QVariant, normalized),
        Q_ARG(QVariant, QVariant())));
    QCOMPARE(normalized.toString(), QStringLiteral(
        "file:///usr/share/bolide-shell/wallpapers/full/"
        "000-flatmesh.jpg"));

    QVariant selected;
    QVERIFY(QMetaObject::invokeMethod(
        m_root, "solidWallpaper",
        Q_RETURN_ARG(QVariant, selected),
        Q_ARG(QVariant, QStringLiteral("#123456"))));
    QCOMPARE(selected.toString(), QStringLiteral("solid:#123456"));
    QVERIFY(QMetaObject::invokeMethod(
        m_root, "normalizedWallpaper",
        Q_RETURN_ARG(QVariant, normalized),
        Q_ARG(QVariant, selected)));
    QCOMPARE(normalized, selected);

    QVariant preview;
    QVERIFY(QMetaObject::invokeMethod(
        m_root, "wallpaperPreview",
        Q_RETURN_ARG(QVariant, preview),
        Q_ARG(QVariant, QStringLiteral(
            "file:///usr/share/bolide-launcher/wallpapers/full/"
            "002-pulse-gradient.qml"))));
    QCOMPARE(preview.toString(), QStringLiteral(
        "file:///usr/share/bolide-shell/wallpapers/180/"
        "002-pulse-gradient.jpg"));

    // A selection saved under a renamed bundled file keeps the same image.
    QVERIFY(QMetaObject::invokeMethod(
        m_root, "normalizedWallpaper",
        Q_RETURN_ARG(QVariant, normalized),
        Q_ARG(QVariant, QStringLiteral(
            "file:///usr/share/bolide-shell/wallpapers/full/"
            "009-xu-xin-celestial-promise.jpg"))));
    QCOMPARE(normalized.toString(), QStringLiteral(
        "file:///usr/share/bolide-shell/wallpapers/full/"
        "009-celestial-promise.jpg"));
    QVERIFY(QMetaObject::invokeMethod(
        m_root, "bundledWallpaper",
        Q_RETURN_ARG(QVariant, bundled),
        Q_ARG(QVariant, normalized)));
    QVERIFY(bundled.toBool());
}

void TestAdaptiveUi::wallpaperPageCanPersistSolidColors()
{
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("wallpaper"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *page = stack->property("currentLayer").value<QObject *>();
    auto *source = page->findChild<QObject *>(
        QStringLiteral("wallpaperSource"));
    QVERIFY(source);
    QVERIFY(QMetaObject::invokeMethod(
        page, "selectSolid",
        Q_ARG(QVariant, QStringLiteral("#10284A"))));
    QCOMPARE(source->property("value").toString(),
             QStringLiteral("solid:#10284A"));
    QVERIFY(page->findChild<QQuickItem *>(
        QStringLiteral("solidWallpaperChoices")));
    QVariant wentBack;
    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "goBack", Q_RETURN_ARG(QVariant, wentBack)));
    QVERIFY(wentBack.toBool());
}

void TestAdaptiveUi::standaloneWallpaperConsumersLoad()
{
    const QDir directory(QStringLiteral(STANDALONE_WALLPAPER_QML_DIR));
    QVERIFY(directory.exists());
    const QStringList pages = {
        QStringLiteral("WallpaperPage.qml"),
        QStringLiteral("WatchfacePage.qml"),
        QStringLiteral("NightstandWatchfacePage.qml"),
        QStringLiteral("WatchfaceSelector.qml")
    };
    for (const QString &page : pages) {
        QQmlComponent component(
            m_engine, QUrl::fromLocalFile(directory.filePath(page)));
        QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    }
}

void TestAdaptiveUi::settingsMenuOpensByPointer_data()
{
    QTest::addColumn<QString>("scale");
    QTest::addColumn<bool>("touch");
    QTest::newRow("standard-mouse") << QStringLiteral("standard") << false;
    QTest::newRow("standard-touch") << QStringLiteral("standard") << true;
    QTest::newRow("large-mouse") << QStringLiteral("extra-large") << false;
    QTest::newRow("large-touch") << QStringLiteral("extra-large") << true;
}

void TestAdaptiveUi::settingsMenuOpensByPointer()
{
    QFETCH(QString, scale);
    QFETCH(bool, touch);
    applyScale(scale, scale);
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    auto *list = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsRootList"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(list);
    QVERIFY(stack);
    QVERIFY(list->setProperty("currentIndex", 0));
    QTest::qWait(200);
    const QPoint point = list->mapToScene(
        QPointF(list->width() / 2, list->height() / 2)).toPoint();
    if (touch) {
        auto *device = QTest::createTouchDevice(QTouchDevice::TouchScreen);
        QTest::touchEvent(m_settingsWindow, device)
            .press(0, point, m_settingsWindow);
        QTest::touchEvent(m_settingsWindow, device)
            .release(0, point, m_settingsWindow);
    } else {
        QTest::mouseClick(m_settingsWindow, Qt::LeftButton,
                         Qt::NoModifier, point);
    }
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *page = stack->property("currentLayer").value<QObject *>();
    QVERIFY(page->findChild<QQuickItem *>(
        QStringLiteral("displayPreferencesFlickable")));
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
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
        "nightstandwatchface", "units", "calendar", "glances",
        "wallpaper", "watchface", "launcher", "usb", "power",
        "powermanager", "health", "about", "theme"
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

void TestAdaptiveUi::glancesPageEditsTheSameKeysAsTheGlanceList()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    const QStringList defaults = {
        "steps", "heart-rate", "calories",
        "app:bolide-calculator.desktop", "calendar"
    };
    const auto idsOf = [](QObject *object, const char *name) {
        QVariant value = object->property(name);
        if (value.userType() == qMetaTypeId<QJSValue>())
            value = value.value<QJSValue>().toVariant();
        return value.toStringList();
    };
    const auto withEdit = [](QStringList ids) {
        ids.append(QStringLiteral("edit"));
        return ids;
    };

    s_launcherRecords = {
        {{"filePath", "/usr/share/applications/bolide-calculator.desktop"},
         {"title", "Calculator"}, {"iconId", "ios-calculator"}},
        {{"filePath", "/usr/share/applications/asteroid-stopwatch.desktop"},
         {"title", "Stopwatch"}, {"iconId", "ios-stopwatch-outline"}},
    };
    MockConfigurationValue stored;
    stored.setKey(QStringLiteral("/desktop/bolide/glances/list"));
    stored.setValue(defaults);
    const auto reset = qScopeGuard([&] {
        stored.setValue(defaults);
        s_launcherRecords.clear();
    });

    // The packaged page must resolve the shared catalogue from the QRC.
    QQmlComponent packaged(m_engine, QUrl(
        QStringLiteral("qrc:/qml/settings/GlancesPage.qml")));
    QVERIFY2(packaged.isReady(), qPrintable(packaged.errorString()));

    // The real glance list, loaded the way the launcher grid loads it.
    QQmlComponent listComponent(m_engine);
    listComponent.setData(R"qml(
        import QtQuick 2.9
        import org.nemomobile.lipstick 0.1
        Item {
            id: grid
            width: 320
            height: 360
            property bool launcherColorOverride: false
            property var launcherModel: LauncherModel {}
            property int currentVerticalPos: 1
            property int currentHorizontalPos: 0
            property var moves: []
            function moveTo(x, y) { moves = moves.concat([[x, y]]) }
            function changeAllowedDirections() {}
            readonly property QtObject indicator: QtObject {
                function animate() {}
            }
            readonly property QtObject leftIndicator: indicator
            readonly property QtObject rightIndicator: indicator
            readonly property QtObject topIndicator: indicator
            readonly property QtObject bottomIndicator: indicator
            Loader {
                objectName: "glanceListLoader"
                anchors.fill: parent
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
    )qml", QUrl::fromLocalFile(QStringLiteral(ADAPTIVE_QML_TEST)));
    QVERIFY2(listComponent.isReady(),
             qPrintable(listComponent.errorString()));
    const std::unique_ptr<QQuickItem> listHost(
        qobject_cast<QQuickItem *>(listComponent.create()));
    QVERIFY2(listHost, qPrintable(listComponent.errorString()));
    auto *loader = listHost->findChild<QObject *>(
        QStringLiteral("glanceListLoader"));
    QVERIFY(loader);
    QTRY_VERIFY(loader->property("item").value<QObject *>());
    auto *glanceList = loader->property("item").value<QObject *>();
    QCOMPARE(idsOf(glanceList, "rows"), withEdit(defaults));
    // The page is on screen, so the system sources are loaded now, lazily.
    QTRY_VERIFY(glanceList->property("everShown").toBool());

    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("glances"))));
    QTest::qWait(80);
    auto *page = qobject_cast<QQuickItem *>(
        stack->property("currentLayer").value<QObject *>());
    QVERIFY(page);
    auto *settingsList = page->findChild<QQuickItem *>(
        QStringLiteral("glancesList"));
    QVERIFY(settingsList);
    auto *contentItem =
        settingsList->property("contentItem").value<QQuickItem *>();
    QVERIFY(contentItem);
    QCOMPARE(settingsList->property("count").toInt(), defaults.size());

    const auto rowAt = [&](int index) -> QQuickItem * {
        QList<QQuickItem *> rows;
        collectNamedItems(
            contentItem, QStringLiteral("glanceSettingsRow"), &rows);
        for (QQuickItem *row : rows) {
            if (row->property("rowIndex").toInt() == index)
                return row;
        }
        return nullptr;
    };
    const auto part = [](QQuickItem *row, const QString &name) {
        QList<QQuickItem *> found;
        collectNamedItems(row, name, &found);
        for (QQuickItem *item : found) {
            if (item->isVisible())
                return item;
        }
        return static_cast<QQuickItem *>(nullptr);
    };
    // Scrolls the list so `item` is on screen, then clicks it.
    const auto reveal = [&](QQuickItem *item) {
        const qreal y =
            item->mapToItem(contentItem, item->boundingRect().center()).y();
        const qreal top = settingsList->property("originY").toReal();
        const qreal bottom = top + contentItem->height()
            - settingsList->height();
        settingsList->setProperty(
            "contentY",
            qBound(top, y - settingsList->height() / 2, qMax(top, bottom)));
    };
    const auto click = [&](QQuickItem *item) {
        QVERIFY(item);
        reveal(item);
        QTest::mouseClick(
            m_settingsWindow, Qt::LeftButton, Qt::NoModifier,
            item->mapToScene(item->boundingRect().center()).toPoint());
    };
    const auto addRow = [&](const QString &id) -> QQuickItem * {
        QList<QQuickItem *> rows;
        collectNamedItems(
            contentItem, QStringLiteral("glanceAddRow"), &rows);
        for (QQuickItem *row : rows) {
            if (row->property("rowGlanceId").toString() == id)
                return row;
        }
        return nullptr;
    };

    // Removing a glance writes the shared key and the list drops the card.
    QTRY_VERIFY(rowAt(0) && rowAt(1) && rowAt(2));
    // The apps load after the rows are built from ids, and the app row
    // must end up with its real title, not the id fallback.
    QObject *addedModel = settingsList->property("model").value<QObject *>();
    QVERIFY(addedModel);
    QJSValue calculatorRow;
    QVERIFY(QMetaObject::invokeMethod(
        addedModel, "get", Q_RETURN_ARG(QJSValue, calculatorRow),
        Q_ARG(int, 3)));
    QCOMPARE(calculatorRow.property(QStringLiteral("glanceTitle")).toString(),
             QStringLiteral("Calculator"));
    QVERIFY(!part(rowAt(1), QStringLiteral("glanceMoveUp")));
    click(part(rowAt(1), QStringLiteral("glanceRemove")));
    QStringList current = defaults;
    current.removeAll(QStringLiteral("heart-rate"));
    QTRY_COMPARE(stored.value().toStringList(), current);
    QTRY_COMPARE(idsOf(glanceList, "rows"), withEdit(current));
    QCOMPARE(settingsList->property("count").toInt(), current.size());
    QTRY_VERIFY(addRow(QStringLiteral("heart-rate")));

    // The remaining glances and every installed app are offered to add;
    // the apps that are not added yet appear, the ones added do not.
    QVERIFY(addRow(QStringLiteral("sleep")));
    QVERIFY(addRow(QStringLiteral("app:asteroid-stopwatch.desktop")));
    QVERIFY(!addRow(QStringLiteral("app:bolide-calculator.desktop")));
    QVERIFY(!addRow(QStringLiteral("steps")));
    // Apps with their own glance are not offered a second time.
    QVERIFY(!addRow(QStringLiteral("app:bolide-fitness.desktop")));

    // Adding appends to the list; the page and the list both follow.
    click(part(addRow(QStringLiteral("sleep")),
               QStringLiteral("glanceAdd")));
    current.append(QStringLiteral("sleep"));
    QTRY_COMPARE(stored.value().toStringList(), current);
    QTRY_COMPARE(idsOf(glanceList, "rows"), withEdit(current));
    QTRY_VERIFY(!addRow(QStringLiteral("sleep")));
    click(part(addRow(QStringLiteral("app:asteroid-stopwatch.desktop")),
               QStringLiteral("glanceAdd")));
    current.append(QStringLiteral("app:asteroid-stopwatch.desktop"));
    QTRY_COMPARE(stored.value().toStringList(), current);
    QTRY_COMPARE(idsOf(glanceList, "rows"), withEdit(current));
    // A name-only app glance is a card of the list.
    QTRY_VERIFY(
        glanceList->property("count").toInt() == current.size() + 1);

    // A change made elsewhere (for example another settings writer) shows
    // up in the page, and the Edit row stays last.
    stored.setValue(defaults);
    QTRY_COMPARE(settingsList->property("count").toInt(), defaults.size());
    QTRY_COMPARE(idsOf(glanceList, "rows"), withEdit(defaults));
    QTRY_VERIFY(addRow(QStringLiteral("sleep")));
    QVERIFY(addRow(QStringLiteral("app:asteroid-stopwatch.desktop")));
    QVERIFY(!addRow(QStringLiteral("heart-rate")));

    // Reorder mode swaps the remove buttons for move buttons and persists.
    auto *reorder = page->findChild<QQuickItem *>(
        QStringLiteral("glancesReorderButton"));
    QVERIFY(reorder);
    // The header is at the very top; scroll there and click it where it is.
    QMetaObject::invokeMethod(settingsList, "positionViewAtBeginning");
    QTRY_VERIFY(reorder->mapToScene(
        reorder->boundingRect().center()).y() > 0);
    QTest::mouseClick(
        m_settingsWindow, Qt::LeftButton, Qt::NoModifier,
        reorder->mapToScene(reorder->boundingRect().center()).toPoint());
    QTRY_VERIFY(page->property("reorderMode").toBool());
    QTRY_VERIFY(part(rowAt(1), QStringLiteral("glanceMoveDown")));
    QVERIFY(!part(rowAt(1), QStringLiteral("glanceRemove")));
    click(part(rowAt(1), QStringLiteral("glanceMoveDown")));
    QStringList swapped = defaults;
    swapped.swapItemsAt(1, 2);
    QTRY_COMPARE(stored.value().toStringList(), swapped);
    QTRY_COMPARE(idsOf(glanceList, "rows"), withEdit(swapped));
    QCOMPARE(settingsList->property("count").toInt(), defaults.size());

    // The first row cannot move up, the last cannot move down.
    click(part(rowAt(0), QStringLiteral("glanceMoveUp")));
    click(part(rowAt(defaults.size() - 1), QStringLiteral("glanceMoveDown")));
    QTest::qWait(30);
    QCOMPARE(stored.value().toStringList(), swapped);

    click(reorder);
    QTRY_VERIFY(!page->property("reorderMode").toBool());

    // Dragging a handle reorders live and saves when the finger lifts.
    reveal(rowAt(0));
    auto *handle = part(rowAt(0), QStringLiteral("glanceDragHandle"));
    QVERIFY(handle);
    const QPointF start =
        handle->mapToScene(handle->boundingRect().center());
    const qreal step = rowAt(1)->y() - rowAt(0)->y();
    QTest::mousePress(m_settingsWindow, Qt::LeftButton, Qt::NoModifier,
                      start.toPoint());
    for (int moved = 1; moved <= 8; ++moved) {
        QTest::mouseMove(
            m_settingsWindow,
            QPoint(start.x(), start.y() + int(step * 2.4 * moved / 8)));
    }
    QTRY_VERIFY(page->property("dragActive").toBool());
    // Only the rows moved so far: nothing is stored until the release.
    QCOMPARE(stored.value().toStringList(), swapped);
    QTest::mouseRelease(
        m_settingsWindow, Qt::LeftButton, Qt::NoModifier,
        QPoint(start.x(), start.y() + int(step * 2.4)));
    QStringList dragged = swapped;
    dragged.move(0, 2);
    QTRY_COMPARE(stored.value().toStringList(), dragged);
    QTRY_COMPARE(idsOf(glanceList, "rows"), withEdit(dragged));
    QVERIFY(!page->property("dragActive").toBool());

    // Removing the last glance leaves only the Edit row.
    stored.setValue(QStringList());
    QTRY_COMPARE(idsOf(glanceList, "rows"), QStringList{"edit"});
    QCOMPARE(settingsList->property("count").toInt(), 0);

    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTest::qWait(30);
    QVERIFY(!stack->property("currentLayer").value<QObject *>());
}

void TestAdaptiveUi::glanceListLoadsSourcesLazilyAndOpensTheEditor()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    const QStringList list = {
        "steps", "heart-rate", "calories", "calendar", "notifications"
    };
    MockConfigurationValue stored;
    stored.setKey(QStringLiteral("/desktop/bolide/glances/list"));
    stored.setValue(list);
    const QDateTime now = QDateTime::currentDateTime();
    s_launcherRecords.clear();
    s_agendaRecords = {
        {{"displayLabel", "Standup"}, {"allDay", false},
         {"startTime", now.addSecs(3600)}, {"endTime", now.addSecs(5400)}},
        {{"displayLabel", "Holiday"}, {"allDay", true},
         {"startTime", now}, {"endTime", now.addDays(1)}},
    };
    s_notificationRecords = {
        {{"appName", "Mail"}, {"summary", "a"}},
        {{"appName", "Mail"}, {"summary", "b"}},
        {{"appName", "Chat"}, {"summary", "c"}},
    };

    QQmlComponent component(m_engine);
    component.setData(R"qml(
        import QtQuick 2.9
        import org.nemomobile.lipstick 0.1
        import "qrc:/qml/desktop.js" as Desktop
        Item {
            id: grid
            width: 320
            height: 360
            property bool launcherColorOverride: false
            property var launcherModel: LauncherModel {}
            property int currentVerticalPos: 0
            property int currentHorizontalPos: 0
            property var moves: []
            property var settingsRequests: []
            function moveTo(x, y) { moves = moves.concat([[x, y]]) }
            function changeAllowedDirections() {}
            function restoreDesktop() { Desktop.showSettingsPage = null }
            readonly property QtObject indicator: QtObject {
                function animate() {}
            }
            readonly property QtObject leftIndicator: indicator
            readonly property QtObject rightIndicator: indicator
            readonly property QtObject topIndicator: indicator
            readonly property QtObject bottomIndicator: indicator
            Component.onCompleted: {
                Desktop.showSettingsPage = function(key) {
                    settingsRequests = settingsRequests.concat([key])
                }
            }
            Loader {
                objectName: "glanceListLoader"
                anchors.fill: parent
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
    )qml", QUrl::fromLocalFile(QStringLiteral(ADAPTIVE_QML_TEST)));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> host(
        qobject_cast<QQuickItem *>(component.create()));
    QVERIFY2(host, qPrintable(component.errorString()));
    const auto restore = qScopeGuard([&] {
        QMetaObject::invokeMethod(host.get(), "restoreDesktop");
        stored.setValue(QStringList{
            "steps", "heart-rate", "calories",
            "app:bolide-calculator.desktop", "calendar"});
        s_agendaRecords.clear();
        s_notificationRecords.clear();
    });
    host->setParentItem(m_window->contentItem());
    host->setZ(10);
    auto *loader = host->findChild<QObject *>(
        QStringLiteral("glanceListLoader"));
    QVERIFY(loader);
    QTRY_VERIFY(loader->property("item").value<QObject *>());
    auto *glanceList = loader->property("item").value<QQuickItem *>();
    QVERIFY(glanceList);
    auto *contentItem =
        glanceList->property("contentItem").value<QQuickItem *>();
    QVERIFY(contentItem);

    // Off screen, nothing of the calendar or notifications is loaded.
    const int loadsBefore = s_sourceLoads;
    QTest::qWait(60);
    QVERIFY(!glanceList->property("everShown").toBool());
    QCOMPARE(s_sourceLoads, loadsBefore);

    // The first visit loads exactly the sources a glance of the list uses.
    host->setProperty("currentVerticalPos", 1);
    QTRY_VERIFY(glanceList->property("everShown").toBool());
    QTRY_COMPARE(s_sourceLoads, loadsBefore + 2);

    const auto cards = [contentItem]() {
        QList<QQuickItem *> result;
        for (auto *item : contentItem->childItems()) {
            if (item->objectName() == QStringLiteral("glanceCardLoader"))
                result.append(item);
        }
        std::sort(result.begin(), result.end(),
                  [](QQuickItem *a, QQuickItem *b) {
                      return a->y() < b->y();
                  });
        return result;
    };
    const auto glanceOf = [](QQuickItem *loader) {
        auto *card = loader->property("item").value<QObject *>();
        return card ? card->property("glance").toMap() : QVariantMap();
    };
    QTRY_COMPARE(cards().size(), list.size() + 1);

    // Three cards fill the screen, and the data of the lazy sources shows.
    const auto visible = cards();
    QVERIFY(visible.at(2)->y() + visible.at(2)->height()
            <= glanceList->height() + 0.5);
    QTRY_VERIFY(glanceOf(visible.at(3)).value("textLeft").toString()
                    .contains(QStringLiteral("Standup")));
    QVERIFY(!glanceOf(visible.at(3)).value("textLeft").toString()
                 .contains(QStringLiteral("Holiday")));
    QTRY_COMPARE(
        glanceOf(visible.at(4)).value("items").toList().size(), 2);
    QCOMPARE(glanceOf(visible.at(5)).value("id").toString(),
             QStringLiteral("edit"));

    // A tap on the Edit row, and a long press on any card, open the menu.
    auto *edit = visible.at(5);
    glanceList->setProperty("contentY", glanceList->property("contentHeight")
        .toReal() - glanceList->height());
    QTRY_VERIFY(!glanceList->property("moving").toBool());
    QTest::mouseClick(
        m_window, Qt::LeftButton, Qt::NoModifier,
        edit->mapToScene(edit->boundingRect().center()).toPoint());
    QTRY_COMPARE(host->property("settingsRequests").toStringList(),
                 QStringList{"glances"});

    glanceList->setProperty("contentY", glanceList->property("originY"));
    auto *first = cards().first();
    const QPoint center =
        first->mapToScene(first->boundingRect().center()).toPoint();
    QTest::mousePress(m_window, Qt::LeftButton, Qt::NoModifier, center);
    QTest::qWait(1000);
    QTest::mouseRelease(m_window, Qt::LeftButton, Qt::NoModifier, center);
    QTRY_COMPARE(host->property("settingsRequests").toStringList().size(), 2);
    QCOMPARE(host->property("settingsRequests").toStringList(),
             (QStringList{"glances", "glances"}));
}

void TestAdaptiveUi::calendarGlanceTapLaunchesTheShippedCalendar()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    // The desktop ids lipstick.conf ships; a base-name mismatch is what made
    // the glance tap launch nothing.
    s_launcherRecords = {
        {{"filePath", "/usr/share/applications/bolide-calculator.desktop"},
         {"title", "Calculator"}},
        {{"filePath", "/usr/share/applications/asteroid-weather.desktop"},
         {"title", "Weather"}},
        {{"filePath", "/usr/share/applications/bolide-calendar.desktop"},
         {"title", "Calendar"}},
    };
    const QDateTime now = QDateTime::currentDateTime();
    s_agendaRecords = {
        {{"displayLabel", "Standup"}, {"allDay", false},
         {"startTime", now.addSecs(3600)}, {"endTime", now.addSecs(5400)}},
    };
    s_notificationRecords.clear();
    s_launchedApps.clear();
    const QStringList defaults = {
        "steps", "heart-rate", "calories",
        "app:bolide-calculator.desktop", "calendar"};
    MockConfigurationValue stored;
    stored.setKey(QStringLiteral("/desktop/bolide/glances/list"));
    stored.setValue(QStringList{"steps", "calendar", "weather"});
    const auto restore = qScopeGuard([&] {
        stored.setValue(defaults);
        s_launcherRecords.clear();
        s_agendaRecords.clear();
        s_launchedApps.clear();
    });

    QQmlComponent component(m_engine);
    component.setData(R"qml(
        import QtQuick 2.9
        import org.nemomobile.lipstick 0.1
        Item {
            id: grid
            width: 320
            height: 360
            property bool launcherColorOverride: false
            property var launcherModel: LauncherModel {}
            property int currentVerticalPos: 1
            property int currentHorizontalPos: 0
            function moveTo(x, y) {}
            function changeAllowedDirections() {}
            readonly property QtObject indicator: QtObject {
                function animate() {}
            }
            readonly property QtObject leftIndicator: indicator
            readonly property QtObject rightIndicator: indicator
            readonly property QtObject topIndicator: indicator
            readonly property QtObject bottomIndicator: indicator
            Loader {
                objectName: "glanceListLoader"
                anchors.fill: parent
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
    )qml", QUrl::fromLocalFile(QStringLiteral(ADAPTIVE_QML_TEST)));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> host(
        qobject_cast<QQuickItem *>(component.create()));
    QVERIFY2(host, qPrintable(component.errorString()));
    host->setParentItem(m_window->contentItem());
    host->setZ(10);
    auto *loader = host->findChild<QObject *>(
        QStringLiteral("glanceListLoader"));
    QVERIFY(loader);
    QTRY_VERIFY(loader->property("item").value<QObject *>());
    auto *glanceList = loader->property("item").value<QQuickItem *>();
    auto *contentItem =
        glanceList->property("contentItem").value<QQuickItem *>();
    QVERIFY(contentItem);
    QTRY_VERIFY(glanceList->property("everShown").toBool());

    const auto cardWithId = [&](const QString &id) -> QQuickItem * {
        for (auto *item : contentItem->childItems()) {
            if (item->objectName() != QStringLiteral("glanceCardLoader"))
                continue;
            auto *card = item->property("item").value<QObject *>();
            if (card && card->property("glance").toMap()
                            .value("id").toString() == id)
                return item;
        }
        return nullptr;
    };
    const auto tap = [&](const QString &id) {
        QTRY_VERIFY(cardWithId(id));
        auto *card = cardWithId(id);
        QTest::mouseClick(
            m_window, Qt::LeftButton, Qt::NoModifier,
            card->mapToScene(card->boundingRect().center()).toPoint());
    };

    tap(QStringLiteral("calendar"));
    QTRY_COMPARE(
        s_launchedApps,
        QStringList{"/usr/share/applications/bolide-calendar.desktop"});
    tap(QStringLiteral("weather"));
    QTRY_COMPARE(
        s_launchedApps,
        (QStringList{"/usr/share/applications/bolide-calendar.desktop",
                     "/usr/share/applications/asteroid-weather.desktop"}));
}

void TestAdaptiveUi::todayTapsOpenTheCalendar()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    const QString calendarFile =
        QStringLiteral("/usr/share/applications/bolide-calendar.desktop");
    s_launcherRecords = {
        {{"filePath", "/usr/share/applications/asteroid-weather.desktop"},
         {"title", "Weather"}},
        {{"filePath", calendarFile}, {"title", "Calendar"}},
    };
    const QDateTime now = QDateTime::currentDateTime();
    s_launchedApps.clear();
    MockConfigurationValue request;
    request.setKey(QStringLiteral("/org/bolideos/calendar/open-request"));
    request.setValue(QString());

    QQmlComponent locale(m_engine);
    locale.setData(
        "import QtQuick 2.9\nQtObject { property int changesObserver: 0 }",
        QUrl());
    const std::unique_ptr<QObject> localeManager(locale.create());
    QVERIFY(localeManager);
    m_engine->rootContext()->setContextProperty(
        QStringLiteral("localeManager"), localeManager.get());
    MockLauncherModel launcher;
    const auto restore = qScopeGuard([&] {
        m_engine->rootContext()->setContextProperty(
            QStringLiteral("localeManager"), static_cast<QObject *>(nullptr));
        request.setValue(QString());
        s_launcherRecords.clear();
        s_agendaRecords.clear();
        s_launchedApps.clear();
    });

    QQuickWindow window;
    window.resize(320, 360);
    const auto open = [&](const QList<QVariantMap> &events)
        -> std::unique_ptr<QQuickItem> {
        s_agendaRecords = events;
        QQmlComponent component(
            m_engine, QUrl(QStringLiteral("qrc:/qml/Today.qml")));
        std::unique_ptr<QQuickItem> today(
            qobject_cast<QQuickItem *>(component.create()));
        if (!today) {
            qWarning("%s", qPrintable(component.errorString()));
            return nullptr;
        }
        today->setProperty(
            "launcher", QVariant::fromValue(static_cast<QObject *>(&launcher)));
        today->setParentItem(window.contentItem());
        today->setWidth(320);
        today->setHeight(360);
        return today;
    };
    const auto named = [](QQuickItem *root, const char *name) {
        QList<QQuickItem *> found;
        collectNamedItems(root, QString::fromLatin1(name), &found);
        return found;
    };
    const auto click = [&](QQuickItem *item, const QPointF &at) {
        QTest::mouseClick(
            &window, Qt::LeftButton, Qt::NoModifier,
            item->mapToScene(at).toPoint());
    };

    auto today = open({
        {{"displayLabel", "Standup"}, {"uniqueId", "evt-1"},
         {"startTime", now}, {"endTime", now.addSecs(1800)}},
    });
    QVERIFY(today);
    window.show();
    QVERIFY(QTest::qWaitForWindowExposed(&window));

    // A tapped event asks the Calendar for that event, then launches it.
    QTRY_COMPARE(named(today.get(), "todayEvent").size(), 1);
    auto *event = named(today.get(), "todayEvent").first();
    click(event, event->boundingRect().center());
    QTRY_COMPARE(s_launchedApps, QStringList{calendarFile});
    const QJsonObject json =
        QJsonDocument::fromJson(request.value().toString().toUtf8()).object();
    QCOMPARE(json.value("uid").toString(), QStringLiteral("evt-1"));
    QCOMPARE(json.value("date").toString(),
             QDate::currentDate().toString(Qt::ISODate));
    QVERIFY(qAbs(json.value("ts").toDouble()
                 - double(QDateTime::currentMSecsSinceEpoch())) < 5000);

    // The header opens the Calendar in its own mode and writes no request.
    const QString written = request.value().toString();
    auto *header = named(today.get(), "todayHeader").value(0);
    QVERIFY(header);
    click(header, header->boundingRect().center());
    QTRY_COMPARE(s_launchedApps.size(), 2);
    QCOMPARE(request.value().toString(), written);

    // With nothing on, the empty page opens the Calendar too.
    today.reset();
    request.setValue(QString());
    today = open({});
    QVERIFY(today);
    QTRY_COMPARE(named(today.get(), "todayEmptyArea").size(), 1);
    auto *empty = named(today.get(), "todayEmptyArea").first();
    QTRY_VERIFY(empty->isEnabled());
    click(empty, QPointF(empty->width() / 2, empty->height() - 4));
    QTRY_COMPARE(s_launchedApps.size(), 3);
    QCOMPARE(request.value().toString(), QString());
    QCOMPARE(s_launchedApps.last(), calendarFile);
}

void TestAdaptiveUi::calendarPageEditsTheAppKeys()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    MockConfigurationValue mode;
    mode.setKey(QStringLiteral("/org/bolideos/calendar/view-mode"));
    mode.setValue(QStringLiteral("upnext"));
    MockConfigurationValue week;
    week.setKey(QStringLiteral("/org/bolideos/calendar/week-start"));
    week.setValue(QStringLiteral("monday"));
    const auto restore = qScopeGuard([&] {
        mode.setValue(QStringLiteral("upnext"));
        week.setValue(QStringLiteral("monday"));
    });

    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("calendar"))));
    QTest::qWait(80);
    auto *page = qobject_cast<QQuickItem *>(
        stack->property("currentLayer").value<QObject *>());
    QVERIFY(page);
    auto *modeOption = page->findChild<QQuickItem *>(
        QStringLiteral("calendarModeOption"));
    auto *weekOption = page->findChild<QQuickItem *>(
        QStringLiteral("calendarWeekStartOption"));
    QVERIFY(modeOption);
    QVERIFY(weekOption);
    const auto shown = [](QQuickItem *option) {
        auto *label = option->findChild<QQuickItem *>(
            QStringLiteral("adaptiveOptionValue"));
        return label ? label->property("text").toString() : QString();
    };
    QCOMPARE(shown(modeOption), QStringLiteral("Up Next"));
    QCOMPARE(shown(weekOption), QStringLiteral("Monday"));

    // The rows write the keys the app reads, and follow outside changes.
    QVERIFY(QMetaObject::invokeMethod(
        modeOption, "choose", Q_ARG(QVariant, 1)));
    QCOMPARE(mode.value().toString(), QStringLiteral("list"));
    QTRY_COMPARE(shown(modeOption), QStringLiteral("List"));
    QVERIFY(QMetaObject::invokeMethod(
        modeOption, "choose", Q_ARG(QVariant, 2)));
    QCOMPARE(mode.value().toString(), QStringLiteral("day"));
    QVERIFY(QMetaObject::invokeMethod(
        modeOption, "choose", Q_ARG(QVariant, 3)));
    QCOMPARE(mode.value().toString(), QStringLiteral("upnext"));
    QVERIFY(QMetaObject::invokeMethod(
        weekOption, "choose", Q_ARG(QVariant, 1)));
    QCOMPARE(week.value().toString(), QStringLiteral("sunday"));
    mode.setValue(QStringLiteral("day"));
    QTRY_COMPARE(shown(modeOption), QStringLiteral("Day"));
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
}

static void collectOverflowingText(
    QQuickItem *item, QQuickItem *scene, const QString &where,
    QStringList *failures)
{
    if (!item || !item->isVisible() || item->opacity() <= 0.0)
        return;
    if (item->inherits("QQuickText")) {
        const QString text = item->property("text").toString();
        if (!text.isEmpty() && item->width() > 0) {
            const QRectF r =
                item->mapRectToItem(scene, item->boundingRect());
            if (r.left() < -0.5 || r.right() > scene->width() + 0.5) {
                failures->append(
                    QStringLiteral("%1: '%2' x=%3..%4")
                        .arg(where, text.left(40))
                        .arg(r.left()).arg(r.right()));
            }
        }
    }
    for (QQuickItem *child : item->childItems())
        collectOverflowingText(child, scene, where, failures);
}

void TestAdaptiveUi::settingsTextStaysInsideTheViewportAtShellScale()
{
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    auto *scene = qobject_cast<QQuickItem *>(m_settingsRoot);
    const QString shotDir = qEnvironmentVariable("BOLIDE_SHOT_DIR");
    const QStringList routes = {
        "", "quickpanel", "time", "date", "timezone", "language",
        "bluetooth", "display", "sound", "nightstand", "units",
        "calendar", "glances", "wallpaper", "watchface", "launcher", "usb",
        "power", "powermanager", "health", "about", "theme"
    };
    QStringList failures;

    for (const QString &size : {QStringLiteral("standard"),
                                QStringLiteral("extra-large")}) {
        applyScale(size, size);
        for (const QString &route : routes) {
            QVERIFY(QMetaObject::invokeMethod(
                m_settingsRoot, "openPage", Q_ARG(QVariant, route)));
            QTest::qWait(120);
            const QString where = size + QLatin1Char('/')
                + (route.isEmpty() ? QStringLiteral("root") : route);
            // The launcher page is a horizontal carousel, so its off-screen
            // pages legitimately sit outside the viewport.
            if (route != QStringLiteral("launcher"))
                collectOverflowingText(scene, scene, where, &failures);
            if (!shotDir.isEmpty()) {
                m_settingsWindow->grabWindow();
                QTest::qWait(150);
                const QImage shot = m_settingsWindow->grabWindow();
                const QString file = QStringLiteral("%1/%2-%3.png").arg(
                    shotDir, size,
                    route.isEmpty() ? QStringLiteral("root") : route);
                if (shot.isNull() || !shot.save(file))
                    qWarning("could not save %s", qPrintable(file));
            }
            if (route.isEmpty())
                continue;
            QVariant wentBack;
            QMetaObject::invokeMethod(
                m_settingsRoot, "goBack",
                Q_RETURN_ARG(QVariant, wentBack));
            QTest::qWait(30);
            if (auto *layer =
                    stack->property("currentLayer").value<QObject *>()) {
                QJSValue pop = layer->property("pop").value<QJSValue>();
                if (pop.isCallable())
                    pop.call();
                QTest::qWait(30);
            }
        }
    }
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    QVERIFY2(failures.isEmpty(), qPrintable(failures.join('\n')));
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
        // The viewport can be shorter than a heading wrapped at the large shell scale,
        // so require the heading to start inside it and fit only when it can.
        QVERIFY(scrolled.top() >= 0 && scrolled.top() < scroll->height());
        if (scrolled.height() <= scroll->height())
            QVERIFY(scroll->boundingRect().contains(scrolled));
        QVERIFY(graph->width() > 0);
        const auto chart = graph->mapRectToItem(scroll, graph->boundingRect());
        QVERIFY(chart.top() >= scrolled.bottom());
        // At the large shell scale the heading and chart cannot share one viewport.
        scroll->setProperty(
            "contentY",
            scroll->property("contentY").toReal() + chart.top() - 8);
        const auto chartInView = graph->mapRectToItem(scroll, graph->boundingRect());
        QVERIFY(chartInView.top() >= 0 && chartInView.top() < scroll->height());
        if (chartInView.height() <= scroll->height())
            QVERIFY(scroll->boundingRect().contains(chartInView));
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
    QTest::addColumn<int>("drift");
    QTest::addColumn<int>("interval");
    QTest::newRow("touch") << true << 0 << 250;
    QTest::newRow("mouse") << false << 0 << 250;
    QTest::newRow("touch-with-drift") << true << 12 << 250;
    QTest::newRow("mouse-with-drift") << false << 12 << 250;
    QTest::newRow("five-second-touch") << true << 0 << 5000;
}

void TestAdaptiveUi::actualWatchfaceHoldOnlyCommitsAfterStationaryPress()
{
    QFETCH(bool, touch);
    QFETCH(int, drift);
    QFETCH(int, interval);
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

            Component {
                id: face
                MouseArea { pressAndHoldInterval: 10000 }
            }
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
    QCOMPARE(grid->property("pressAndHoldInterval").toInt(), 5000);
    grid->setProperty("pressAndHoldInterval", interval);
    grid->setParentItem(m_window->contentItem());
    grid->setZ(10);
    grid->setPosition(QPointF(20, 20));
    grid->setSize(QSizeF(280, 320));
    QElapsedTimer heldFor;
    qint64 emittedAt = -1;
    connect(qobject_cast<GestureFilterArea *>(grid.get()),
            &GestureFilterArea::pressAndHold, grid.get(),
            [&] { emittedAt = heldFor.elapsed(); });

    const QPoint point(160, 180);
    const QPoint heldPoint = point + QPoint(drift, 0);
    heldFor.start();
    if (touch) {
        auto sequence = QTest::touchEvent(m_window, touchDevice);
        sequence.press(0, point, m_window).commit();
        if (drift)
            sequence.move(0, heldPoint, m_window).commit();
        QTest::qWait(interval * 4 / 5);
        QCOMPARE(grid->property("holdCount").toInt(), 0);
        QTest::qWait(interval / 5 + 150);
        sequence.release(0, heldPoint, m_window).commit();
    } else {
        QTest::mousePress(
            m_window, Qt::LeftButton, Qt::NoModifier, point);
        if (drift)
            QTest::mouseMove(m_window, heldPoint);
        QTest::qWait(interval * 4 / 5);
        QCOMPARE(grid->property("holdCount").toInt(), 0);
        QTest::qWait(interval / 5 + 150);
        QTest::mouseRelease(
            m_window, Qt::LeftButton, Qt::NoModifier, heldPoint);
    }
    QTRY_COMPARE(grid->property("holdCount").toInt(), 1);
    QVERIFY(emittedAt >= interval);

    grid->setProperty("holdCount", 0);
    if (touch) {
        auto sequence = QTest::touchEvent(m_window, touchDevice);
        sequence.press(0, point, m_window).commit();
        sequence.release(0, point, m_window).commit();
    } else {
        QTest::mouseClick(m_window, Qt::LeftButton, Qt::NoModifier, point);
    }
    QTest::qWait(interval + 50);
    QCOMPARE(grid->property("holdCount").toInt(), 0);

    if (touch) {
        auto sequence = QTest::touchEvent(m_window, touchDevice);
        sequence.press(0, point, m_window).commit();
        sequence.move(0, QPoint(10, 180), m_window).commit();
        QTest::qWait(interval + 50);
        sequence.release(0, QPoint(10, 180), m_window).commit();
    } else {
        QTest::mousePress(m_window, Qt::LeftButton, Qt::NoModifier, point);
        QTest::mouseMove(m_window, QPoint(10, 180));
        QTest::qWait(interval + 50);
        QTest::mouseRelease(m_window, Qt::LeftButton, Qt::NoModifier, QPoint(10, 180));
    }
    QCOMPARE(grid->property("holdCount").toInt(), 0);

    drag(
        m_window,
        QPoint(160, 120),
        QPoint(160, 250),
        touchDevice);
    QTest::qWait(interval + 50);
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

void TestAdaptiveUi::strideFaceReadsOnlyTodaysStepsWhileAwake()
{
    MockWallClock clock;
    clock.setTime(QDateTime(QDate(2026, 12, 9), QTime(10, 8)));
    clock.setEnabled(false);
    QQmlContext context(m_engine->rootContext());
    context.setContextProperty(QStringLiteral("wallClock"), &clock);
    context.setContextProperty(QStringLiteral("watchfacePreview"), false);
    context.setContextProperty(QStringLiteral("watchfaceVisible"), true);
    context.setContextProperty(QStringLiteral("displayAmbient"), false);
    QQmlComponent component(m_engine, QUrl::fromLocalFile(
        QStringLiteral(STRIDE_WATCHFACE_QML)));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> face(
        qobject_cast<QQuickItem *>(component.create(&context)));
    QVERIFY2(face, qPrintable(component.errorString()));
    face->setSize(QSizeF(320, 360));
    auto *health = face->findChild<MockDBusInterface *>(
        QStringLiteral("strideHealth"));
    QVERIFY(health);
    QCOMPARE(health->service(), QStringLiteral("org.bolideos.powerd"));
    QCOMPARE(health->path(), QStringLiteral("/org/bolideos/powerd"));
    QVERIFY(!health->signalsEnabled());
    QVERIFY(health->methods().isEmpty());
    QCOMPARE(face->property("todaySteps").toDouble(), -1.0);

    auto summary = [](const QString &day, const QJsonValue &total) {
        return QString::fromUtf8(QJsonDocument(QJsonObject{
            {"version", 1}, {"available", true}, {"day", day},
            {"steps", QJsonObject{{"available", true}, {"total", total}}}
        }).toJson(QJsonDocument::Compact));
    };
    const QString valid = summary(QStringLiteral("2026-12-09"), 3210);
    clock.setEnabled(true);
    QCOMPARE(health->methods(), QStringList{QStringLiteral("GetHealthSummary")});
    health->replyHealth(valid);
    QCOMPARE(face->property("todaySteps").toDouble(), 3210.0);
    QVERIFY(face->property("healthFault").toString().isEmpty());

    clock.setTime(clock.time().addSecs(60));
    QCOMPARE(health->methods().size(), 2);
    clock.setEnabled(false);
    clock.setTime(clock.time().addSecs(60));
    QCOMPARE(health->methods().size(), 2);
    clock.setEnabled(true);
    QCOMPARE(health->methods().size(), 2); // At most one outstanding call.
    health->replyHealth(valid);
    QCOMPARE(health->methods().size(), 3); // Replaces the old wake's reply.
    health->replyHealth(summary(QStringLiteral("2026-12-09"), 4000));
    QCOMPARE(face->property("todaySteps").toDouble(), 4000.0);

    const QStringList invalid = {
        QStringLiteral("{"),
        summary(QStringLiteral("2026-12-08"), 7000),
        summary(QStringLiteral("2026-12-09"), -1),
        summary(QStringLiteral("2026-12-09"), 3.5),
        summary(QStringLiteral("2026-12-09"), QStringLiteral("9000")),
        QStringLiteral("{\"version\":1,\"day\":\"2026-12-09\","
                       "\"steps\":{\"available\":false,\"total\":0}}")
    };
    for (const QString &reply : invalid) {
        QVERIFY(QMetaObject::invokeMethod(face.get(), "refreshSteps"));
        health->replyHealth(reply);
        QCOMPARE(face->property("todaySteps").toDouble(), -1.0);
        QVERIFY(!face->property("healthFault").toString().isEmpty());
    }
    QVERIFY(QMetaObject::invokeMethod(face.get(), "refreshSteps"));
    health->replyHealth(summary(QStringLiteral("2026-12-09"), 0));
    QCOMPARE(face->property("todaySteps").toDouble(), 0.0);
    QVERIFY(face->property("healthFault").toString().isEmpty());

    QVERIFY(QMetaObject::invokeMethod(face.get(), "refreshSteps"));
    health->replyHealth(QStringLiteral("Service unavailable"), false);
    QCOMPARE(face->property("todaySteps").toDouble(), -1.0);
    QVERIFY(!face->property("healthFault").toString().isEmpty());
    clock.setTime(QDateTime(QDate(2026, 12, 10), QTime(0, 0)));
    health->replyHealth(summary(QStringLiteral("2026-12-10"), 17));
    QCOMPARE(face->property("todaySteps").toDouble(), 17.0);

    face->setVisible(false);
    const int hiddenCalls = health->methods().size();
    clock.setTime(clock.time().addSecs(60));
    QCOMPARE(health->methods().size(), hiddenCalls);
    face->setVisible(true);
    QCOMPARE(health->methods().size(), hiddenCalls + 1);
    context.setContextProperty(QStringLiteral("watchfaceVisible"), false);
    health->replyHealth(summary(QStringLiteral("2026-12-10"), 888));
    const int coveredCalls = health->methods().size();
    clock.setTime(clock.time().addSecs(60));
    QCOMPARE(health->methods().size(), coveredCalls);
    context.setContextProperty(QStringLiteral("watchfaceVisible"), true);
    QCOMPARE(health->methods().size(), coveredCalls + 1);
    context.setContextProperty(QStringLiteral("displayAmbient"), true);
    health->replyHealth(summary(QStringLiteral("2026-12-10"), 999));
    QCOMPARE(face->property("todaySteps").toDouble(), 17.0);
    const int ambientCalls = health->methods().size();
    clock.setTime(clock.time().addSecs(60));
    QCOMPARE(health->methods().size(), ambientCalls);
    QCOMPARE(m_fitnessHost.preloadCount(), 0);
}

void TestAdaptiveUi::strideFaceLayouts_data()
{
    QTest::addColumn<QSize>("size");
    QTest::addColumn<bool>("round");
    QTest::addColumn<QString>("scale");
    QTest::addColumn<bool>("twelveHour");
    QTest::newRow("round") << QSize(320, 320) << true
                         << QStringLiteral("standard") << false;
    QTest::newRow("rectangle") << QSize(320, 360) << false
                             << QStringLiteral("standard") << false;
    QTest::newRow("round-large") << QSize(280, 280) << true
                               << QStringLiteral("extra-large") << true;
    QTest::newRow("rectangle-large") << QSize(240, 280) << false
                                   << QStringLiteral("extra-large") << true;
    QTest::newRow("round-nonsquare") << QSize(360, 320) << true
                                   << QStringLiteral("extra-large") << false;
    QTest::newRow("small-preview") << QSize(112, 128) << true
                                 << QStringLiteral("standard") << true;
}

void TestAdaptiveUi::strideFaceLayouts()
{
    QFETCH(QSize, size);
    QFETCH(bool, round);
    QFETCH(QString, scale);
    QFETCH(bool, twelveHour);
    const auto resetLayout = qScopeGuard([&] {
        m_window->resize(320, 360);
        s_deviceSpecs->setHasRoundScreen(false);
        applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    });
    s_deviceSpecs->setHasRoundScreen(round);
    applyScale(scale, scale);
    MockWallClock clock;
    clock.setTime(QDateTime(QDate(2026, 12, 9), QTime(10, 8)));
    MockConfigurationValue format;
    format.setValue(twelveHour);
    QQmlContext context(m_engine->rootContext());
    context.setContextProperty(QStringLiteral("wallClock"), &clock);
    context.setContextProperty(QStringLiteral("watchfacePreview"), true);
    context.setContextProperty(QStringLiteral("use12H"), &format);
    QQmlComponent component(m_engine, QUrl::fromLocalFile(
        QStringLiteral(STRIDE_WATCHFACE_QML)));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> face(
        qobject_cast<QQuickItem *>(component.create(&context)));
    QVERIFY2(face, qPrintable(component.errorString()));
    face->setSize(size);
    face->setParentItem(m_window->contentItem());
    face->setZ(20);
    m_window->resize(size);
    QTest::qWait(50);
    auto *content = face->findChild<QQuickItem *>(
        QStringLiteral("strideSafeContent"));
    QVERIFY(content);
    auto *fill = face->findChild<QQuickItem *>(
        QStringLiteral("strideBackgroundFill"));
    QCOMPARE(fill->property("color").value<QColor>(), QColor(Qt::black));
    auto *time = face->findChild<QQuickItem *>(QStringLiteral("strideTime"));
    QCOMPARE(time->property("text").toString(),
             twelveHour ? QStringLiteral("10:08 am") : QStringLiteral("10:08"));
    QCOMPARE(face->findChild<QQuickItem *>(QStringLiteral("strideSteps"))
                 ->property("text").toString(), QStringLiteral("--"));
    QVERIFY(face->findChild<MockDBusInterface *>(QStringLiteral("strideHealth"))
                ->methods().isEmpty());
    face->setProperty("todaySteps", 12345);
    QTest::qWait(20);

    const QRectF viewport{QPointF(), QSizeF(size)};
    for (auto *item : content->findChildren<QQuickItem *>()) {
        if (!item->property("text").isValid())
            continue;
        const QRectF rect = item->mapRectToItem(
            face.get(), QRectF(0, 0, item->width(), item->height()));
        QVERIFY2(viewport.contains(rect), qPrintable(item->objectName()));
        QVERIFY2(item->property("contentWidth").toReal() <= item->width() + 1,
                 qPrintable(item->objectName()));
        QVERIFY2(item->property("contentHeight").toReal() <= item->height() + 1,
                 qPrintable(item->objectName()));
        if (round) {
            const qreal radius = qMin(size.width(), size.height()) / 2.0;
            for (const QPointF &corner :
                 {rect.topLeft(), rect.topRight(), rect.bottomLeft(), rect.bottomRight()}) {
                for (int x : {-1, 1}) {
                    for (int y : {-1, 1}) {
                        const QPointF shifted = corner
                            + QPointF(x * size.width() * 0.02, y * size.height() * 0.02);
                        QVERIFY(QLineF(viewport.center(), shifted).length() <= radius);
                    }
                }
            }
        }
    }
    const QString previewDirectory = qEnvironmentVariable("BOLIDE_WATCHFACE_PREVIEW_DIR");
    if (!previewDirectory.isEmpty() && scale == QLatin1String("standard")
            && size.width() == 320) {
        QImage preview = m_window->grabWindow();
        QVERIFY(!preview.isNull());
        QCOMPARE(preview.pixelColor(0, 0), QColor(Qt::black));
        preview.setText(QStringLiteral("Description"),
                        QStringLiteral("Host QML preview; sample time, steps and battery, not device data"));
        QVERIFY(preview.save(QDir(previewDirectory).filePath(
            round ? QStringLiteral("stride-watchface-round.png")
                  : QStringLiteral("stride-watchface-rectangle.png"))));
    }
    context.setContextProperty(QStringLiteral("powerdDisplay"),
                               QVariantMap{{"batteryKnown", false}, {"batteryLevel", 0}});
    QTRY_COMPARE(face->findChild<QQuickItem *>(QStringLiteral("strideBattery"))
                     ->property("text").toString(), QStringLiteral("--"));
}

void TestAdaptiveUi::strideFaceLoadsInTheCanonicalPickerWithoutHealthRequests()
{
    QTemporaryDir assets;
    QVERIFY(assets.isValid());
    QVERIFY(QDir(assets.path()).mkdir(QStringLiteral("watchfaces")));
    const QString facePath = assets.filePath(QStringLiteral("watchfaces/020-stride.qml"));
    QVERIFY(QFile::link(QStringLiteral(STRIDE_WATCHFACE_QML), facePath));
    QQmlComponent component(m_engine, QUrl(QStringLiteral(
        "qrc:/qml/settings/WatchfacePage.qml")));
    const std::unique_ptr<QQuickItem> page(qobject_cast<QQuickItem *>(
        component.createWithInitialProperties({
            {"assetPath", QUrl::fromLocalFile(assets.path()).toString() + "/"}
        })));
    QVERIFY2(page, qPrintable(component.errorString()));
    page->setSize(QSizeF(320, 360));
    page->setParentItem(m_window->contentItem());
    page->setZ(30);
    auto *grid = page->findChild<QQuickItem *>(QStringLiteral("watchfacePreviewGrid"));
    QVERIFY(grid);
    QTRY_COMPARE(grid->property("count").toInt(), 1);
    QTRY_VERIFY(findVisualItem(page.get(), QStringLiteral("strideWatchface")));
    auto *preview = findVisualItem(page.get(), QStringLiteral("strideWatchface"));
    QVERIFY(preview->property("previewMode").toBool());
    QVERIFY(preview->findChild<MockDBusInterface *>(QStringLiteral("strideHealth"))
                ->methods().isEmpty());
    QTest::mouseClick(m_window, Qt::LeftButton, Qt::NoModifier, QPoint(80, 60));
    QTRY_COMPARE(page->property("watchface").toString(), QUrl::fromLocalFile(facePath).toString());
}

void TestAdaptiveUi::strideBackgroundSettingsUseAnIndependentPreference()
{
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QQmlComponent wallpaper(m_engine, QUrl(QStringLiteral(
        "qrc:/qml/settings/WallpaperPage.qml")));
    const std::unique_ptr<QObject> globalWallpaper(wallpaper.create());
    QVERIFY2(globalWallpaper, qPrintable(wallpaper.errorString()));
    auto *globalSource = globalWallpaper->findChild<QObject *>(
        QStringLiteral("wallpaperSource"));
    const QVariant previousGlobal = globalSource->property("value");
    globalSource->setProperty("value", QStringLiteral("solid:#331933"));

    MockWallClock clock;
    QQmlContext context(m_engine->rootContext());
    context.setContextProperty(QStringLiteral("wallClock"), &clock);
    context.setContextProperty(QStringLiteral("watchfacePreview"), true);
    QQmlComponent faceComponent(m_engine, QUrl::fromLocalFile(
        QStringLiteral(STRIDE_WATCHFACE_QML)));
    const std::unique_ptr<QObject> face(faceComponent.create(&context));
    QVERIFY2(face, qPrintable(faceComponent.errorString()));
    auto *faceSource = face->findChild<QObject *>(QStringLiteral("strideBackground"));
    QCOMPARE(faceSource->property("value").toString(), QStringLiteral("solid:#000000"));

    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "openPage",
                                     Q_ARG(QVariant, QStringLiteral("watchface"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *page = stack->property("currentLayer").value<QObject *>();
    page->setProperty("watchface", QStringLiteral(
        "file:///usr/share/bolide-shell/watchfaces/020-stride.qml"));
    auto *button = page->findChild<QQuickItem *>(
        QStringLiteral("watchfaceBackgroundButton"));
    QVERIFY(button);
    QTRY_VERIFY(button->isVisible());
    QTest::mouseClick(m_settingsWindow, Qt::LeftButton, Qt::NoModifier,
                     button->mapToScene(QPointF(button->width() / 2, button->height() / 2))
                         .toPoint());
    QTRY_COMPARE(stack->property("currentLayer").value<QObject *>()->objectName(),
                 QStringLiteral("strideBackgroundPage"));
    auto *backgroundPage = stack->property("currentLayer").value<QObject *>();
    auto *source = backgroundPage->findChild<QObject *>(QStringLiteral("wallpaperSource"));
    QCOMPARE(source->property("key"), faceSource->property("key"));
    QVERIFY(QMetaObject::invokeMethod(source->parent(), "selectSolid",
                                     Q_ARG(QVariant, QStringLiteral("#10284A"))));
    QTRY_COMPARE(faceSource->property("value").toString(), QStringLiteral("solid:#10284A"));
    QCOMPARE(globalSource->property("value").toString(), QStringLiteral("solid:#331933"));
    const std::unique_ptr<QObject> reopenedFace(faceComponent.create(&context));
    QVERIFY(reopenedFace);
    QCOMPARE(reopenedFace->findChild<QObject *>(QStringLiteral("strideBackground"))
                 ->property("value").toString(), QStringLiteral("solid:#10284A"));

    QTemporaryDir images;
    QVERIFY(images.isValid());
    QImage image(4, 4, QImage::Format_RGB32);
    image.fill(Qt::cyan);
    const QString imagePath = images.filePath(QStringLiteral("background.png"));
    QVERIFY(image.save(imagePath));
    source->setProperty("value", QUrl::fromLocalFile(imagePath).toString());
    QTRY_VERIFY(face->findChild<QObject *>(QStringLiteral("strideBackgroundImage")));
    QTRY_COMPARE(face->findChild<QObject *>(QStringLiteral("strideBackgroundImage"))
                     ->property("status").toInt(), 1);
    clock.setEnabled(false);
    auto *loader = face->findChild<QObject *>(QStringLiteral("strideBackgroundLoader"));
    QTRY_VERIFY(!loader->property("active").toBool());
    source->setProperty("value", QStringLiteral("solid:#000000"));
    globalSource->setProperty("value", previousGlobal);
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
}

void TestAdaptiveUi::bundledStrideBackgroundsCanBeSelected_data()
{
    QTest::addColumn<QString>("filename");
    QTest::addColumn<bool>("round");
    for (const QString &name : {QStringLiteral("003-prism-tide"),
                                QStringLiteral("004-solar-ember"),
                                QStringLiteral("005-polar-night"),
                                QStringLiteral("006-obsidian"),
                                QStringLiteral("007-astral-vanguard"),
                                QStringLiteral("008-celestial-ascension"),
                                QStringLiteral("009-celestial-promise"),
                                QStringLiteral("010-sword-mist"),
                                QStringLiteral("011-star-gate"),
                                QStringLiteral("012-lotus-tide"),
                                QStringLiteral("013-azure-serpent"),
                                QStringLiteral("014-summit-dawn"),
                                QStringLiteral("015-violet-storm"),
                                QStringLiteral("016-crimson-pagoda"),
                                QStringLiteral("017-ember-rings"),
                                QStringLiteral("018-frost-phoenix"),
                                QStringLiteral("019-spirit-sea")}) {
        QTest::newRow(qPrintable(name + QStringLiteral("-round"))) << name << true;
        QTest::newRow(qPrintable(name + QStringLiteral("-rectangle"))) << name << false;
    }
}

void TestAdaptiveUi::bundledStrideBackgroundsCanBeSelected()
{
    QFETCH(QString, filename);
    QFETCH(bool, round);
    const QSize size(320, round ? 320 : 360);
    MockConfigurationValue preference;
    preference.setKey(QStringLiteral("/desktop/bolide/watchfaces/stride/background"));
    preference.setDefaultValue(QStringLiteral("solid:#000000"));
    const QVariant previous = preference.value();
    const auto restore = qScopeGuard([&] {
        preference.setValue(previous);
        s_deviceSpecs->setHasRoundScreen(false);
        m_window->resize(320, 360);
    });
    s_deviceSpecs->setHasRoundScreen(round);
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    m_window->resize(size);
    const QDir wallpapers(QDir(QStringLiteral(SHELL_WALLPAPERS_DIR)).absolutePath());
    QVariant bundled;
    QVERIFY(QMetaObject::invokeMethod(
        m_root, "bundledWallpaper", Q_RETURN_ARG(QVariant, bundled),
        Q_ARG(QVariant, QStringLiteral(
            "file:///usr/share/asteroid-launcher/wallpapers/full/")
            + filename + QStringLiteral(".jpg"))));
    QVERIFY(bundled.toBool());
    const QString imagePath = wallpapers.filePath(QStringLiteral("full/") + filename
                                                   + QStringLiteral(".jpg"));
    QImage original(imagePath);
    QVERIFY(!original.isNull());
    QCOMPARE(original.size(), QSize(512, 512));
    for (int pixels : {140, 160, 180, 200, 227}) {
        QImage thumbnail(wallpapers.filePath(QString::number(pixels)
                                             + QLatin1Char('/') + filename
                                             + QStringLiteral(".jpg")));
        QVERIFY(!thumbnail.isNull());
        QCOMPARE(thumbnail.size(), QSize(pixels, pixels));
    }

    QQmlComponent pickerComponent(
        m_engine, QUrl(QStringLiteral("qrc:/qml/settings/WallpaperPage.qml")));
    const std::unique_ptr<QQuickItem> picker(
        qobject_cast<QQuickItem *>(pickerComponent.beginCreate(m_engine->rootContext())));
    QVERIFY2(picker, qPrintable(pickerComponent.errorString()));
    picker->setProperty("assetPath", QUrl::fromLocalFile(
        wallpapers.absolutePath() + QLatin1Char('/')).toString());
    picker->setProperty("configurationKey", preference.key());
    picker->setProperty("defaultBackground", QStringLiteral("solid:#000000"));
    picker->setParentItem(m_window->contentItem());
    picker->setSize(size);
    picker->setZ(40);
    pickerComponent.completeCreate();
    auto *grid = picker->findChild<QQuickItem *>(QStringLiteral("wallpaperGrid"));
    QVERIFY(grid);
    QQuickItem *choice = nullptr;
    const int index = QDir(wallpapers.filePath(QStringLiteral("full")))
        .entryList({QStringLiteral("*.jpg"), QStringLiteral("*.png"),
                    QStringLiteral("*.svg")}, QDir::Files, QDir::Name)
        .indexOf(filename + QStringLiteral(".jpg"));
    QVERIFY(index >= 0);
    // The grid only creates delegates near the viewport, so scroll to the row first.
    QTRY_VERIFY(grid->property("cellHeight").toReal() > 0);
    grid->setProperty("contentY", (index / 2) * grid->property("cellHeight").toReal());
    QTRY_VERIFY((choice = findVisualItem(
        picker.get(), QStringLiteral("wallpaperChoice-") + filename)));
    grid->setProperty("contentY", choice->y());
    QTest::qWait(50);
    const QPoint click = choice->mapToScene(
        QPointF(choice->width() / 2, choice->height() / 2)).toPoint();
    QVERIFY(QRect(QPoint(), size).contains(click));
    QTest::mouseClick(m_window, Qt::LeftButton, Qt::NoModifier, click);
    QTRY_COMPARE(QUrl(preference.value().toString()).toLocalFile(), imagePath);
    picker->setVisible(false);

    MockWallClock clock;
    clock.setTime(QDateTime(QDate(2026, 12, 9), QTime(10, 8)));
    QQmlContext context(m_engine->rootContext());
    context.setContextProperty(QStringLiteral("wallClock"), &clock);
    context.setContextProperty(QStringLiteral("watchfacePreview"), true);
    context.setContextProperty(QStringLiteral("displayAmbient"), false);
    context.setContextProperty(QStringLiteral("powerdDisplay"),
                               QVariantMap{{"batteryKnown", true}, {"batteryLevel", 87}});
    QQmlComponent faceComponent(m_engine, QUrl::fromLocalFile(
        QStringLiteral(STRIDE_WATCHFACE_QML)));
    const std::unique_ptr<QQuickItem> face(
        qobject_cast<QQuickItem *>(faceComponent.beginCreate(&context)));
    QVERIFY2(face, qPrintable(faceComponent.errorString()));
    face->setParentItem(m_window->contentItem());
    face->setSize(size);
    face->setZ(40);
    faceComponent.completeCreate();
    QQuickItem *image = nullptr;
    QTRY_VERIFY((image = face->findChild<QQuickItem *>(
        QStringLiteral("strideBackgroundImage"))));
    QTRY_COMPARE(image->property("status").toInt(), 1);
    QCOMPARE(QUrl(image->property("source").toString()).toLocalFile(), imagePath);
    QCOMPARE(face->property("failedBackground").toString(), QString());
    QVERIFY(face->findChild<MockDBusInterface *>(QStringLiteral("strideHealth"))
                ->methods().isEmpty());
    face->setProperty("todaySteps", 12345);
    const QString previews = qEnvironmentVariable("BOLIDE_BACKGROUND_PREVIEW_DIR");
    if (!previews.isEmpty()) {
        QTest::qWait(100);
        QImage preview = m_window->grabWindow();
        QVERIFY(!preview.isNull());
        preview.setText(QStringLiteral("Description"),
                        QStringLiteral("Host QML preview; sample time, steps and battery"));
        QVERIFY(preview.save(QDir(previews).filePath(
            filename + (round ? QStringLiteral("-round.png")
                              : QStringLiteral("-rectangle.png")))));
    }
    context.setContextProperty(QStringLiteral("displayAmbient"), true);
    QTRY_VERIFY(!face->findChild<QQuickItem *>(QStringLiteral("strideBackgroundImage")));
    QCOMPARE(face->findChild<QQuickItem *>(QStringLiteral("strideBackgroundFill"))
                 ->property("color").value<QColor>(), QColor(Qt::black));
    context.setContextProperty(QStringLiteral("displayAmbient"), false);
    QTRY_VERIFY(face->findChild<QQuickItem *>(QStringLiteral("strideBackgroundImage")));
    clock.setEnabled(false);
    auto *loader = face->findChild<QObject *>(QStringLiteral("strideBackgroundLoader"));
    QTRY_VERIFY(!loader->property("active").toBool());
    QTRY_VERIFY(!face->findChild<QQuickItem *>(QStringLiteral("strideBackgroundImage")));
}

void TestAdaptiveUi::minuteWatchfacesLoad_data()
{
    QTest::addColumn<QString>("filename");
    const QDir faces(QFileInfo(QStringLiteral(STRIDE_WATCHFACE_QML)).absolutePath());
    for (const QString &filename : faces.entryList(
             {QStringLiteral("002-*.qml"), QStringLiteral("003-*.qml"),
              QStringLiteral("005-*.qml"), QStringLiteral("006-*.qml"),
              QStringLiteral("009-*.qml"), QStringLiteral("010-*.qml"),
              QStringLiteral("013-*.qml"), QStringLiteral("014-*.qml"),
              QStringLiteral("016-*.qml"), QStringLiteral("017-*.qml"),
              QStringLiteral("019-*.qml")}, QDir::Files))
        QTest::newRow(qPrintable(filename)) << faces.filePath(filename);
}

void TestAdaptiveUi::minuteWatchfacesLoad()
{
    QFETCH(QString, filename);
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    MockWallClock clock;
    clock.setTime(QDateTime(QDate(2026, 12, 9), QTime(10, 8, 17)));
    QQmlComponent environment(m_engine);
    environment.setData(R"(
        import QtQuick 2.9
        QtObject {
            property QtObject use12H: QtObject { property bool value: false }
            property QtObject localeManager: QtObject { property int changesObserver: 0 }
            property QtObject compositor: QtObject {
                property bool displayAmbient: false
                signal displayAmbientEntered()
                signal displayAmbientLeft()
            }
            property QtObject burnInProtectionManager: QtObject {
                property real widthOffset: 0
                property real heightOffset: 0
                property real leftOffset: 0
                property real rightOffset: 0
                property real topOffset: 0
                property real bottomOffset: 0
            }
        }
    )", QUrl());
    const std::unique_ptr<QObject> globals(environment.create());
    QVERIFY2(globals, qPrintable(environment.errorString()));
    QQmlContext context(m_engine->rootContext());
    context.setContextProperty(QStringLiteral("wallClock"), &clock);
    context.setContextProperty(QStringLiteral("watchfacePreview"), true);
    context.setContextProperty(QStringLiteral("watchfaceVisible"), true);
    context.setContextProperty(QStringLiteral("displayAmbient"), false);
    context.setContextProperty(QStringLiteral("nightstand"), false);
    for (const char *name : {"use12H", "localeManager", "compositor",
                             "burnInProtectionManager"})
        context.setContextProperty(QString::fromLatin1(name),
                                   globals->property(name).value<QObject *>());

    QStringList errors;
    const auto connection = connect(
        m_engine, &QQmlEngine::warnings, this,
        [&errors](const QList<QQmlError> &warnings) {
            for (const auto &warning : warnings) {
                if (warning.description().contains(QStringLiteral("ReferenceError"))
                    || warning.description().contains(QStringLiteral("TypeError")))
                    errors.append(warning.toString());
            }
        });
    const auto disconnectWarnings = qScopeGuard([&] { disconnect(connection); });
    QQmlComponent component(m_engine, QUrl::fromLocalFile(filename));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> face(
        qobject_cast<QQuickItem *>(component.beginCreate(&context)));
    QVERIFY2(face, qPrintable(component.errorString()));
    m_window->resize(320, 360);
    face->setParentItem(m_window->contentItem());
    face->setSize(QSizeF(320, 360));
    face->setZ(40);
    component.completeCreate();
    QTest::qWait(1100);
    const auto clockAppearance = [&face] {
        QVariantList values;
        for (auto *object : face->findChildren<QObject *>()) {
            for (const char *property : {"text", "angle", "hour", "minute", "second"})
                if (object->metaObject()->indexOfProperty(property) >= 0)
                    values.append(object->property(property));
        }
        return values;
    };
    const QVariantList before = clockAppearance();
    clock.setTime(clock.time().addSecs(1));
    QCoreApplication::processEvents();
    QCOMPARE(clockAppearance(), before);
    clock.setTime(clock.time().addSecs(60));
    globals->property("use12H").value<QObject *>()->setProperty("value", true);
    globals->property("localeManager").value<QObject *>()->setProperty("changesObserver", 1);
    applyScale(QStringLiteral("large"), QStringLiteral("standard"),
               QStringLiteral("DejaVu Sans"));
    if (filename.endsWith(QStringLiteral("010-analog-aviator.qml"))) {
        for (const auto &color : {QStringLiteral("black"), QString()}) {
            QTest::mouseDClick(m_window, Qt::LeftButton, Qt::NoModifier, QPoint(160, 180));
            QTest::mouseRelease(m_window, Qt::LeftButton, Qt::NoModifier, QPoint(160, 180));
            QCOMPARE(face->property("currentColor").toString(), color);
        }
    }
    if (filename.endsWith(QStringLiteral("019-digital-msdos.qml"))) {
        auto *cursor = face->findChild<QQuickItem *>(QStringLiteral("dosCursor"));
        QVERIFY(cursor);
        QCOMPARE(cursor->opacity(), 1.0);
        QTest::qWait(1200);
        QCOMPARE(cursor->opacity(), 1.0);
    }
    QVERIFY2(errors.isEmpty(), qPrintable(errors.join(QLatin1Char('\n'))));
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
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
    const int refreshCount =
        m_fitnessHost.glanceRefreshCount();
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
            property int homeClickCount: 0

            Component {
                id: face
                MouseArea {
                    objectName: "homeMouseArea"
                    anchors.fill: parent
                    preventStealing: true
                    onClicked: grid.homeClickCount++
                }
            }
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
    auto *homeMouseArea = grid->findChild<QQuickItem *>(
        QStringLiteral("homeMouseArea"));
    QVERIFY(homeMouseArea);
    homeMouseArea->grabMouse();
    homeMouseArea->setKeepMouseGrab(true);
    QTRY_COMPARE(m_window->mouseGrabberItem(), homeMouseArea);
    auto *tilePanel = grid->property("tilePanel").value<QObject *>();
    QVERIFY(tilePanel);
    QTRY_VERIFY(tilePanel->property("item").value<QObject *>());
    auto *list = tilePanel->property("item").value<QObject *>();
    QTRY_VERIFY(list->property("count").toInt() >= 3);
    QCOMPARE(
        list->property("cacheBuffer").toReal(),
        list->property("count").toInt()
            * list->property("cardHeight").toReal());
    auto *contentItem = list->property("contentItem").value<QQuickItem *>();
    QVERIFY(contentItem);
    const auto cards = [contentItem]() {
        QList<QQuickItem *> result;
        for (auto *item : contentItem->childItems()) {
            if (item->objectName() == QStringLiteral("glanceCardLoader"))
                result.append(item);
        }
        return result;
    };
    QTRY_COMPARE(cards().size(), list->property("count").toInt());
    const auto prewarmedCards = cards();

    drag(m_window, QPoint(160, 280), QPoint(160, 90), touchDevice);
    QTRY_COMPARE(grid->property("currentVerticalPos").toInt(), 1);
    QCOMPARE(grid->property("homeClickCount").toInt(), 0);
    QTest::qWait(150);
    QCOMPARE(m_fitnessHost.glanceRefreshCount(), refreshCount);
    QTRY_COMPARE(grid->property("contentY").toReal(), -720.0);
    QTRY_VERIFY(list->property("atYBeginning").toBool());
    QVERIFY(grid->property("toBottomAllowed").toBool());

    const qreal beginning = list->property("originY").toReal();
    drag(m_window, QPoint(160, 280), QPoint(160, 90), touchDevice);
    QTRY_VERIFY(list->property("contentY").toReal() > beginning + 100);
    QTRY_VERIFY(!list->property("moving").toBool());
    QTRY_VERIFY(!list->property("atYBeginning").toBool());
    QCOMPARE(cards(), prewarmedCards);
    QVERIFY(!grid->property("toBottomAllowed").toBool());
    QTest::qWait(1500);
    QCOMPARE(m_fitnessHost.glanceRefreshCount(), refreshCount);
    drag(m_window, QPoint(160, 120), QPoint(160, 195), touchDevice);
    QCOMPARE(grid->property("currentVerticalPos").toInt(), 1);
    QTRY_VERIFY(!list->property("moving").toBool());
    QTest::qWait(100);
    QCOMPARE(m_fitnessHost.glanceRefreshCount(), refreshCount);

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

void TestAdaptiveUi::glanceOpensFitnessDirectlyOnTheRequestedPage()
{
    QQmlComponent component(m_engine, QUrl(QStringLiteral("qrc:/qml/SettingsPanel.qml")));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> panel(qobject_cast<QQuickItem *>(component.create()));
    QVERIFY2(panel, qPrintable(component.errorString()));
    panel->setParentItem(m_settingsWindow->contentItem());
    panel->setZ(10);

    // Steps, calories and heart rate publish a card that resolves through the
    // fallback table; the view must be created on that page, not on its
    // default page and routed afterwards.
    const QVector<QPair<QVariantMap, QString>> requests = {
        {{{"id", "steps"}}, QStringLiteral("steps-history")},
        {{{"id", "heart-rate"}}, QStringLiteral("heart-rate-history")},
        {{{"glanceId", "heart-rate"}, {"pageId", "body-metrics"}},
         QStringLiteral("heart-rate-history")},
        {{{"id", "sleep"}}, QStringLiteral("sleep-overview")},
        {{{"id", "training-readiness"}, {"pageId", "readiness"}},
         QStringLiteral("readiness")},
    };
    for (const auto &request : requests) {
        emit m_glanceRegistry.glanceActivationRequested(request.first);
        QTRY_VERIFY(panel->findChild<QObject *>(QStringLiteral("mockFitnessView")));
        const QPointer<QObject> fitness =
            panel->findChild<QObject *>(QStringLiteral("mockFitnessView"));
        QTRY_VERIFY(fitness->property("navStates").toList().size() > 0);
        QCOMPARE(fitness->property("navStates").toStringList(),
                 QStringList{QStringLiteral("l2")});
        QCOMPARE(fitness->property("pageId").toString(), request.second);
        QCOMPARE(fitness->property("initialPageId").toString(), request.second);
        QVERIFY(fitness->property("returnToHost").toBool());
        QCOMPARE(fitness->property("openGlanceCalls").toInt(), 0);

        QVERIFY(QMetaObject::invokeMethod(panel.get(), "goBack"));
        QTRY_VERIFY(fitness.isNull());
    }

    // A request the view cannot land on is still reported, not hidden.
    emit m_glanceRegistry.glanceActivationRequested({{"id", "calories"}});
    QTRY_VERIFY(panel->findChild<QObject *>(QStringLiteral("mockFitnessView")));
    const QPointer<QObject> unknown =
        panel->findChild<QObject *>(QStringLiteral("mockFitnessView"));
    QTRY_COMPARE(unknown->property("openGlanceCalls").toInt(), 1);
    QCOMPARE(unknown->property("navState").toString(), QStringLiteral("l1"));
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "goBack"));
    QTRY_VERIFY(unknown.isNull());

    // A view that is already live is routed, not recreated.
    emit m_glanceRegistry.glanceActivationRequested({{"id", "steps"}});
    QTRY_VERIFY(panel->findChild<QObject *>(QStringLiteral("mockFitnessView")));
    const QPointer<QObject> live =
        panel->findChild<QObject *>(QStringLiteral("mockFitnessView"));
    QTRY_COMPARE(live->property("pageId").toString(), QStringLiteral("steps-history"));
    emit m_glanceRegistry.glanceActivationRequested({{"id", "sleep"}});
    QTRY_COMPARE(live->property("pageId").toString(), QStringLiteral("sleep-overview"));
    QCOMPARE(live->property("openGlanceCalls").toInt(), 1);
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "goBack"));
    QTRY_VERIFY(live.isNull());
}

namespace {
// The device compositor incubates pages a slice per frame, which is why a
// Settings page takes a visible amount of time; a bare test engine completes
// them synchronously. This controller makes the creation window observable.
class ManualIncubation : public QQmlIncubationController
{
public:
    explicit ManualIncubation(QQmlEngine *engine) : m_engine(engine)
    {
        m_engine->setIncubationController(this);
    }
    ~ManualIncubation() override { m_engine->setIncubationController(nullptr); }

    void step()
    {
        if (incubatingObjectCount() > 0)
            incubateFor(1);
    }

    // Runs one incubation slice and one event-loop turn per iteration and
    // calls sample() after each, until done() or a 10 s limit.
    template <typename Done, typename Sample>
    bool run(Done done, Sample sample)
    {
        QElapsedTimer timer;
        timer.start();
        while (!done() && timer.elapsed() < 10000) {
            step();
            QTest::qWait(1);
            sample();
        }
        return done();
    }

private:
    QQmlEngine *m_engine;
};

QQuickItem *settingsRootMenu(QQuickItem *panel)
{
    return panel->findChild<QQuickItem *>(QStringLiteral("settingsRootList"));
}

QObject *settingsLayerStack(QQuickItem *panel)
{
    return panel->findChild<QObject *>(QStringLiteral("settingsLayerStack"));
}

int settingsLayerCount(QQuickItem *panel)
{
    auto *stack = settingsLayerStack(panel);
    return stack ? stack->property("layers").toList().size() : 0;
}
}

void TestAdaptiveUi::settingsDeepLinkNeverShowsTheRootMenuWhileLoading()
{
    ManualIncubation incubation(m_engine);
    QQmlComponent component(m_engine, QUrl(QStringLiteral("qrc:/qml/SettingsPanel.qml")));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> panel(qobject_cast<QQuickItem *>(component.create()));
    QVERIFY2(panel, qPrintable(component.errorString()));
    panel->setParentItem(m_settingsWindow->contentItem());
    panel->setProperty("displayOn", true);

    // Cold: the Settings content is not loaded when the editor is requested,
    // which is how the Glances list reaches it right after a wake.
    QVERIFY(!settingsRootMenu(panel.get()));
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "showPage", Q_ARG(QVariant, QStringLiteral("glances"))));

    bool rootMenuEverVisible = false;
    bool sawPendingPage = false;
    const auto sample = [&] {
        auto *root = settingsRootMenu(panel.get());
        rootMenuEverVisible |= root && root->isVisible();
        auto *stack = settingsLayerStack(panel.get());
        sawPendingPage |= stack && stack->property("pageCreationPending").toBool();
    };
    QVERIFY(incubation.run([&] { return settingsLayerCount(panel.get()) > 0; }, sample));
    QCOMPARE(settingsLayerCount(panel.get()), 1);
    QVERIFY2(sawPendingPage, "the page was never observed while being created");
    QVERIFY2(!rootMenuEverVisible,
             "the Settings menu was visible while the requested page loaded");
    QVERIFY(!settingsRootMenu(panel.get())->isVisible());
    auto *layer = qvariant_cast<QQuickItem *>(
        settingsLayerStack(panel.get())->property("currentLayer"));
    QVERIFY(layer);
    QVERIFY(layer->isVisible());

    // Warm: the Settings content is already loaded and showing its menu.
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "suspend"));
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "show"));
    QVERIFY(settingsRootMenu(panel.get())->isVisible());
    QCOMPARE(settingsLayerCount(panel.get()), 0);

    QVERIFY(QMetaObject::invokeMethod(panel.get(), "showPage", Q_ARG(QVariant, QStringLiteral("glances"))));
    QVERIFY(settingsLayerStack(panel.get())->property("pageCreationPending").toBool());
    QVERIFY(!settingsRootMenu(panel.get())->isVisible());
    rootMenuEverVisible = false;
    QVERIFY(incubation.run([&] { return settingsLayerCount(panel.get()) > 0; }, sample));
    QCOMPARE(settingsLayerCount(panel.get()), 1);
    QVERIFY(!rootMenuEverVisible);
    QVERIFY(!settingsRootMenu(panel.get())->isVisible());
}

void TestAdaptiveUi::settingsDeepLinkKeepsBackNavigationAndFallsBackToTheMenu()
{
    ManualIncubation incubation(m_engine);
    QQmlComponent component(m_engine, QUrl(QStringLiteral("qrc:/qml/SettingsPanel.qml")));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> panel(qobject_cast<QQuickItem *>(component.create()));
    QVERIFY2(panel, qPrintable(component.errorString()));
    panel->setParentItem(m_settingsWindow->contentItem());
    panel->setProperty("displayOn", true);

    QVERIFY(QMetaObject::invokeMethod(panel.get(), "show"));
    // The root menu exists before the async Loader publishes its item; a
    // request made in between is queued, not started.
    QVERIFY(incubation.run(
        [&] { return settingsRootMenu(panel.get()) != nullptr && incubation.incubatingObjectCount() == 0; },
        [] {}));
    QVERIFY(settingsRootMenu(panel.get())->isVisible());
    auto *stack = settingsLayerStack(panel.get());
    QVERIFY(stack);
    const auto pageReady = [&] { return settingsLayerCount(panel.get()) > 0; };

    // A request the Settings menu does not know leaves the menu usable.
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "showPage", Q_ARG(QVariant, QStringLiteral("no-such-page"))));
    QVERIFY(settingsRootMenu(panel.get())->isVisible());
    QVERIFY(!stack->property("directPagePending").toBool());

    // Backing out while the page is still being created restores the menu
    // instead of leaving the panel blank.
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "showPage", Q_ARG(QVariant, QStringLiteral("glances"))));
    QVERIFY(stack->property("pageCreationPending").toBool());
    QVERIFY(!settingsRootMenu(panel.get())->isVisible());
    QVariant wentBack;
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "goBack", Q_RETURN_ARG(QVariant, wentBack)));
    QVERIFY(wentBack.toBool());
    QVERIFY(!stack->property("pageCreationPending").toBool());
    QVERIFY(!stack->property("directPagePending").toBool());
    QVERIFY(settingsRootMenu(panel.get())->isVisible());
    QCOMPARE(settingsLayerCount(panel.get()), 0);
    // The engine finishes (and discards) the cancelled page in the background.
    QVERIFY(incubation.run([&] { return incubation.incubatingObjectCount() == 0; }, [] {}));
    QCOMPARE(settingsLayerCount(panel.get()), 0);
    QVERIFY(settingsRootMenu(panel.get())->isVisible());
    m_engine->collectGarbage();

    // Once the page is up, back pops one layer to the menu as before.
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "showPage", Q_ARG(QVariant, QStringLiteral("glances"))));
    QVERIFY(incubation.run(pageReady, [] {}));
    QVERIFY(!settingsRootMenu(panel.get())->isVisible());
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "goBack", Q_RETURN_ARG(QVariant, wentBack)));
    QVERIFY(wentBack.toBool());
    QCOMPARE(settingsLayerCount(panel.get()), 0);
    QVERIFY(settingsRootMenu(panel.get())->isVisible());

    // A page opened from the menu itself keeps the menu showing meanwhile.
    QVERIFY(QMetaObject::invokeMethod(
        stack->parent(), "openPage", Q_ARG(QVariant, QStringLiteral("glances"))));
    QVERIFY(stack->property("pageCreationPending").toBool());
    QVERIFY(settingsRootMenu(panel.get())->isVisible());
    QVERIFY(incubation.run(pageReady, [] {}));
    QVERIFY(incubation.run([&] { return incubation.incubatingObjectCount() == 0; }, [] {}));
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
    qmlRegisterType<MockLauncherModel>(
        "org.nemomobile.lipstick", 0, 1, "LauncherModel");
    qmlRegisterType<MockNotificationListModel>(
        "org.nemomobile.lipstick", 0, 1, "NotificationListModel");
    qmlRegisterType<MockAgendaModel>(
        "org.nemomobile.calendar", 1, 0, "AgendaModel");
    qmlRegisterSingletonType<MockFileInfo>(
        "org.asteroid.utils", 1, 0, "FileInfo",
        [](QQmlEngine *, QJSEngine *) {
            return static_cast<QObject *>(new MockFileInfo);
        });
    qmlRegisterSingletonType(
        QUrl::fromLocalFile(QStringLiteral(UI_SCALE_QML)),
        "org.bolide.ui", 1, 0, "UiScale");
    qmlRegisterSingletonType(
        QUrl::fromLocalFile(QStringLiteral(SHELL_UI_SCALE_QML)),
        "org.bolide.shellui", 1, 0, "UiScale");
    qmlRegisterSingletonType(
        QUrl::fromLocalFile(QStringLiteral(THEME_QML)),
        "org.bolide.theme", 1, 0, "Theme");
    qmlRegisterSingletonType(
        QUrl::fromLocalFile(QStringLiteral(GLANCE_STYLE_QML)),
        "org.bolide.glances", 1, 0, "GlanceStyle");
}

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    registerAdaptiveTypes();
    TestAdaptiveUi test;
    return QTest::qExec(&test, argc, argv);
}

#include "tst_adaptiveui.moc"
