#include <QFontDatabase>
#include <QGuiApplication>
#include <functional>
#include <QAbstractListModel>
#include <QDateTime>
#include <QJsonArray>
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
#include "townsearch.h"
#include "wallpaperstore.h"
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

// Canned powerd replies for the power menu tests; other methods never answer.
static QHash<QString, QJSValue> s_powerdReplies;
static QList<QPair<QString, QVariantList>> s_powerdCalls;

static void servePowerd()
{
    const auto reply = [](const char *method, const char *json) {
        s_powerdReplies.insert(QLatin1String(method),
                               QJSValue(QString::fromUtf8(json)));
    };
    reply("GetBandSchedule",
          R"({"available":true,"enabled":true,"bedtime_minute":1380,)"
          R"("wake_minute":420,"state":"armed","vetoes":[],)"
          R"("heart_rate_supported":true,"heart_rate":true,)"
          R"("estimated_percent_per_hour_min":0.1,)"
          R"("estimated_percent_per_hour_max":0.3})");
    reply("GetButtons", R"([{"code":750,"action":"workout"}])");
    reply("GetActiveProfile", "week");
    reply("GetProfile", R"({"id":"week","name":"Normal"})");
    reply("GetProfiles", R"([{"id":"week","name":"Normal"}])");
    reply("GetCurrentState",
          R"({"battery":{"level":82,"health_percent":96,)"
          R"("charge_limit_enabled":true,"charge_limit_percent":90}})");
    reply("GetBatteryPrediction",
          R"({"charging":false,"hours_remaining":52})");
    reply("GetPhoneSyncState",
          R"({"active":false,"paused":"airplane","airplane":true,)"
          R"("phone_known":true,"apps":["link"],"name":"ticwatch",)"
          R"("last_result":"incomplete"})");
    reply("GetRadioSyncSchedule",
          R"({"bluetooth":{"interval_minutes":-1,"start_minute":0},)"
          R"("wifi":{"interval_minutes":720,"start_minute":0}})");
    reply("GetWorkoutProfiles",
          R"({"outdoor_run":"health_outdoor","outdoor_walk":"health_indoor","indoor_run":"health_indoor",)"
          R"("treadmill":"health_indoor","hike":"hike_balanced",)"
          R"("ultra_hike":"ultra_saver_outdoor","swimming":"week"})");
    reply("GetWorkoutProfileChoices",
          R"([{"id":"week","name":"Normal",)"
          R"("description":"Steps, and heart rate every 10 minutes. Same as every day."},)"
          R"({"id":"health_indoor","name":"GPS off",)"
          R"("description":"Steps, and heart rate every second. For walks and indoors."},)"
          R"({"id":"health_outdoor","name":"GPS on",)"
          R"("description":"Steps, heart rate every second and GPS."},)"
          R"({"id":"hike_balanced","name":"GPS on, long hike",)"
          R"("description":"GPS every minute, heart rate every 15 seconds. Saves battery."},)"
          R"({"id":"ultra_saver_outdoor","name":"GPS on, ultra hike",)"
          R"("description":"GPS every minute, heart rate every 30 minutes. Lasts longest."},)"
          R"({"id":"performance_outdoor","name":"GPS on, phone linked",)"
          R"("description":"Like GPS on, and Bluetooth stays on. Uses the most battery."}])");
}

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
        const QString &method, const QVariantList &arguments = {},
        const QJSValue &success = {}, const QJSValue &failure = {})
    {
        m_methods.append(method);
        s_powerdCalls.append({method, arguments});
        if (s_powerdReplies.contains(method) && success.isCallable()) {
            QJSValue(success).call({s_powerdReplies.value(method)});
            return;
        }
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
    Q_PROPERTY(QString timezone READ timezone WRITE setTimezone NOTIFY timezoneChanged)

public:
    Q_INVOKABLE void setTime(int, int) {}
    Q_INVOKABLE void setDate(const QDateTime &) {}

    // The watch has one time zone, whoever asks.
    static QString s_timezone;
    QString timezone() const { return s_timezone; }
    void setTimezone(const QString &timezone)
    {
        s_timezone = timezone;
        emit timezoneChanged();
    }

signals:
    void timezoneChanged();
};

QString MockDateTimeSettings::s_timezone = QStringLiteral("America/Los_Angeles");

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

class MockRadioControl : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString radio MEMBER m_radio NOTIFY radioChanged)
    Q_PROPERTY(bool requested READ requested NOTIFY requestedChanged)
    Q_PROPERTY(bool starting READ starting CONSTANT)
    Q_PROPERTY(bool serviceAvailable READ serviceAvailable CONSTANT)
    Q_PROPERTY(QString lastError READ lastError CONSTANT)

public:
    bool requested() const { return m_requested; }
    bool starting() const { return false; }
    bool serviceAvailable() const { return true; }
    QString lastError() const { return {}; }
    Q_INVOKABLE void setRequested(bool on)
    {
        if (m_requested != on) {
            m_requested = on;
            emit requestedChanged();
        }
    }
    Q_INVOKABLE void toggle() { setRequested(!m_requested); }

signals:
    void radioChanged();
    void requestedChanged();
    void failed(const QString &reason);

private:
    QString m_radio;
    bool m_requested = false;
};

class MockBluetoothModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool powered READ powered CONSTANT)
    Q_PROPERTY(bool connected READ connected CONSTANT)
    Q_PROPERTY(bool scanning MEMBER m_scanning NOTIFY scanningChanged)
    Q_PROPERTY(bool discovering READ discovering CONSTANT)
    Q_PROPERTY(QString lastError READ lastError CONSTANT)

public:
    static QList<QVariantList> s_rows;

    int rowCount(const QModelIndex &parent = QModelIndex()) const override
    {
        return parent.isValid() ? 0 : s_rows.size();
    }
    QVariant data(const QModelIndex &index, int role) const override
    {
        return s_rows.value(index.row()).value(role - Qt::UserRole - 1);
    }
    QHash<int, QByteArray> roleNames() const override
    {
        return {{Qt::UserRole + 1, "name"}, {Qt::UserRole + 2, "address"},
                {Qt::UserRole + 3, "paired"}, {Qt::UserRole + 4, "connected"},
                {Qt::UserRole + 5, "status"},
                {Qt::UserRole + 6, "heartRateStrap"}};
    }
    bool available() const { return true; }
    bool powered() const { return false; }
    bool connected() const { return false; }
    bool discovering() const { return false; }
    QString lastError() const { return {}; }
    Q_INVOKABLE void activate(int row)
    {
        if (s_rows.value(row).value(5).toBool()) {
            emit heartRateStrapChosen(s_rows.at(row).at(1).toString(),
                                      s_rows.at(row).at(0).toString());
        }
    }
    Q_INVOKABLE void rescan() {}

signals:
    void scanningChanged();
    void heartRateStrapChosen(const QString &address, const QString &name);

private:
    bool m_scanning = false;
};

QList<QVariantList> MockBluetoothModel::s_rows;

// Stand-ins for the libconnman-qt types the Wi-Fi page and quick panel use.
class MockConnmanTechnologyModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(QString name MEMBER m_name)
    Q_PROPERTY(bool powered READ powered NOTIFY poweredChanged)
    Q_PROPERTY(bool scanning READ scanning CONSTANT)
    Q_PROPERTY(bool connected READ connected CONSTANT)

public:
    int rowCount(const QModelIndex &parent = QModelIndex()) const override
    {
        Q_UNUSED(parent)
        return 0;
    }
    QVariant data(const QModelIndex &, int) const override { return {}; }
    bool powered() const { return false; }
    bool scanning() const { return false; }
    bool connected() const { return false; }
    Q_INVOKABLE void requestScan() {}

signals:
    void poweredChanged();

private:
    QString m_name;
};

class MockConnmanObject : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString path MEMBER m_path)

public:
    Q_INVOKABLE void sendUserReply(const QVariantMap &) {}

private:
    QString m_path;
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
    Q_PROPERTY(bool available READ available WRITE setAvailable
                   NOTIFY availableChanged)

public:
    // What the next control created by QML starts with: PulseAudio up and
    // reporting 50, unless a test says the audio stack is down.
    inline static bool s_initialAvailable = true;
    inline static int s_initialVolume = 50;
    inline static int s_requestAudioCalls = 0;
    inline static int s_releaseAudioCalls = 0;
    inline static MockVolumeControl *s_last = nullptr;

    explicit MockVolumeControl(QObject *parent = nullptr)
        : QObject(parent), m_volume(s_initialVolume),
          m_available(s_initialAvailable)
    {
        s_last = this;
    }
    ~MockVolumeControl() override
    {
        if (s_last == this)
            s_last = nullptr;
    }

    int volume() const { return m_volume; }
    void setVolume(int volume)
    {
        if (m_volume != volume) {
            m_volume = volume;
            emit volumeChanged();
        }
    }
    bool available() const { return m_available; }
    void setAvailable(bool available)
    {
        if (m_available != available) {
            m_available = available;
            emit availableChanged();
        }
    }

    Q_INVOKABLE void refresh() {}
    Q_INVOKABLE void requestAudio() { ++s_requestAudioCalls; }
    Q_INVOKABLE void releaseAudio() { ++s_releaseAudioCalls; }

signals:
    void volumeChanged();
    void availableChanged();

private:
    int m_volume;
    bool m_available;
};

// Stands in for the small native helpers behind the pull-down's tiles.
class MockTileControl : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool active MEMBER active NOTIFY changed)
    Q_PROPERTY(bool playing MEMBER playing NOTIFY changed)
    Q_PROPERTY(bool hasTrack MEMBER hasTrack NOTIFY changed)
    Q_PROPERTY(QString profile MEMBER profile NOTIFY changed)
    Q_PROPERTY(QString event MEMBER event NOTIFY changed)

public:
    bool active = false, playing = false, hasTrack = false;
    QString profile = QStringLiteral("general"), event;

    Q_INVOKABLE void toggle()
    {
        active = !active;
        emit changed();
    }
    Q_INVOKABLE void play() {}
    Q_INVOKABLE void launchApp(const QString &app) { s_launched << app; }
    inline static QStringList s_launched;

signals:
    void changed();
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
    Q_INVOKABLE bool exists(const QString &path) const
    {
        return QFile::exists(QUrl(path).toLocalFile());
    }
};

class MockDeviceSpecs : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool hasRoundScreen READ hasRoundScreen
                   WRITE setHasRoundScreen NOTIFY hasRoundScreenChanged)
    Q_PROPERTY(bool needsBurnInProtection READ needsBurnInProtection CONSTANT)
    Q_PROPERTY(bool hasSpeaker READ hasSpeaker CONSTANT)
    Q_PROPERTY(bool hasWlan READ hasWlan CONSTANT)
    Q_PROPERTY(qreal borderGestureWidth READ borderGestureWidth CONSTANT)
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
    qreal borderGestureWidth() const { return 0.1; }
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
    Q_PROPERTY(bool inputPolicySupported READ inputPolicySupported CONSTANT)
    Q_PROPERTY(bool wakeGesturesSupported READ inputPolicySupported CONSTANT)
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
    bool inputPolicySupported() const { return true; }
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
    Q_PROPERTY(bool workoutActive MEMBER workoutActive
                   NOTIFY workoutActiveChanged)

public:
    bool workoutActive = false;
    bool ready() const { return m_ready; }
    QString error() const { return m_ready ? QString() : QStringLiteral("Fitness unavailable"); }
    QUrl qmlEntryUrl() const { return QUrl::fromLocalFile(QStringLiteral(MOCK_FITNESS_VIEW)); }
    QVariantMap activeGlance() const { return m_activeGlance; }
    int workoutRequests() const { return m_workoutRequests; }
    int preloadCount() const { return m_preloadCount; }
    int glanceRefreshCount() const { return m_glanceRefreshCount; }
    int publisherRequests() const { return m_publisherRequests; }
    int scheduledRefreshes() const { return m_scheduledRefreshes; }
    int cancelledRefreshes() const { return m_cancelledRefreshes; }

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
    Q_INVOKABLE void ensureGlancePublisher() { ++m_publisherRequests; }
    Q_INVOKABLE void scheduleGlanceRefresh() { ++m_scheduledRefreshes; }
    Q_INVOKABLE void cancelGlanceRefresh() { ++m_cancelledRefreshes; }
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
    void workoutActiveChanged();
    void glancesPageRequested();

private:
    bool m_ready = false;
    int m_preloadCount = 0;
    QVariantMap m_activeGlance;
    int m_workoutRequests = 0;
    int m_glanceRefreshCount = 0;
    int m_publisherRequests = 0;
    int m_scheduledRefreshes = 0;
    int m_cancelledRefreshes = 0;
};

class MockGlanceRegistry : public QObject
{
    Q_OBJECT

public:
    Q_INVOKABLE QVariantList allGlances() const { return glances; }

    // What Fitness has published; a test sets it and emits glancesChanged.
    QVariantList glances;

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
    Q_PROPERTY(QString body MEMBER body CONSTANT)
    Q_PROPERTY(QDateTime timestamp MEMBER timestamp CONSTANT)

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
        , body(values.value("body").toString())
        , timestamp(values.value("timestamp").toDateTime())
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
    QString body;
    QDateTime timestamp;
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
    QVariant data(const QModelIndex &index, int role) const override
    {
        return role == Qt::UserRole ? QVariant::fromValue(get(index.row())) : QVariant();
    }
    QHash<int, QByteArray> roleNames() const override
    {
        return {{Qt::UserRole, "object"}};
    }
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

    // One at a time, in lipstick's signal order.
    void insertRecord(int index, const QVariantMap &record)
    {
        beginInsertRows({}, index, index);
        m_items.insert(index, new MockRecord(record, this));
        endInsertRows();
        emit itemAdded(m_items.at(index));
        emit itemCountChanged();
    }
    void removeRecord(int index)
    {
        beginRemoveRows({}, index, index);
        MockRecord *item = m_items.takeAt(index);
        endRemoveRows();
        emit itemRemoved(item);
        emit itemCountChanged();
        item->deleteLater();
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
        s_latest = this;
        setRecords(s_notificationRecords);
    }

    inline static MockNotificationListModel *s_latest = nullptr;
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

// The alarms of nemo-qml-plugin-alarms: the roles the Alarm glance reads.
static QList<QVariantMap> s_alarmRecords;

class MockAlarmsModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(bool populated READ populated CONSTANT)

public:
    enum { EnabledRole = Qt::UserRole + 1, HourRole, MinuteRole, DaysRole };

    explicit MockAlarmsModel(QObject *parent = nullptr)
        : QAbstractListModel(parent), m_items(s_alarmRecords)
    {
        ++s_sourceLoads;
        s_instance = this;
    }
    ~MockAlarmsModel() override
    {
        if (s_instance == this)
            s_instance = nullptr;
    }

    static MockAlarmsModel *instance() { return s_instance; }
    bool populated() const { return true; }

    QHash<int, QByteArray> roleNames() const override
    {
        return {{Qt::DisplayRole, "title"}, {Qt::UserRole, "alarm"},
                {EnabledRole, "enabled"}, {HourRole, "hour"},
                {MinuteRole, "minute"}, {DaysRole, "daysOfWeek"}};
    }
    int rowCount(const QModelIndex &parent = {}) const override
    {
        return parent.isValid() ? 0 : m_items.size();
    }
    QVariant data(const QModelIndex &index, int role) const override
    {
        if (!index.isValid())
            return {};
        const QVariantMap &item = m_items.at(index.row());
        switch (role) {
        case EnabledRole: return item.value("enabled");
        case HourRole: return item.value("hour");
        case MinuteRole: return item.value("minute");
        case DaysRole: return item.value("days");
        default: return {};
        }
    }

    // What the Alarm app does: switch an alarm on or off.
    void setEnabled(int row, bool enabled)
    {
        m_items[row]["enabled"] = enabled;
        emit dataChanged(index(row), index(row), {EnabledRole});
    }

private:
    static inline MockAlarmsModel *s_instance = nullptr;
    QList<QVariantMap> m_items;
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

// Pictures for a person to look at, only when asked for.
void saveShot(QQuickWindow &window, const QString &name)
{
    const QString dir = qEnvironmentVariable("BOLIDE_SHOT_DIR");
    if (dir.isEmpty())
        return;
    window.show();
    QVERIFY(QTest::qWaitForWindowExposed(&window));
    window.grabWindow().save(dir + QLatin1Char('/') + name + QStringLiteral(".png"));
}

class TestAdaptiveUi : public QObject
{
    Q_OBJECT

private slots:
    void initTestCase();
    void cleanupTestCase();
    void swipePagesFollowTheSettingAndNotificationsNeverMoveTheReader();
    void pullDownTilesActAndNeverDimTheScreenByAccident();
    void settingsRootSurvivesDisplayOffWithoutFitnessPreload();
    void menuRowsGrowAndWrapAtExtraLarge();
    void glanceCardUsesReadableRolesAtStandardSize();
    void selectedGlanceCardHasAFatBarAndKeepsItsText();
    void longGlanceCardGrowsAtExtraLarge();
    void detailPagerPagesByKeysAndShowsDots();
    void detailPagerBuildsOnlyTheShownPage();
    void everyDetailBodyKindFitsTheScreen_data();
    void everyDetailBodyKindFitsTheScreen();
    void detailDayArrowsHaveBigHitBoxesAndStepTheDay();
    void horizontalDetailDraggedPastItsFirstPageGoesBack();
    void weatherDetailOpensHourlyDaysAndAirPages();
    void sunDetailStepsThroughDaysAndTapSetsTheRidge();
    void sunDetailWithoutLocationExplainsWhatIsMissing();
    void aTownTypedOnTheKeysSetsTheZoneAndTheSun_data();
    void aTownTypedOnTheKeysSetsTheZoneAndTheSun();
    void vo2DetailPagesSidewaysThroughPredictionsAndHikes();
    void vo2DetailWithoutARecordSaysSo();
    void trainingDetailPagesVerticallyThroughLoadAndRecovery();
    void trainingEffectDetailPagesAerobicAnaerobicWorkout();
    void enduranceDetailPredictsAndListsHikes();
    void lastActivityDetailShowsTheActivityAndItsHistory();
    void stepsDetailPagesTodayWeekAndDistance();
    void heartRateDetailPagesNowAndWeek();
    void sleepDetailPagesNightPhasesAverageAndScore();
    void caloriesDetailPagesTodayAndWeek();
    void readinessDetailPagesNumberAndWhatItIsMadeOf();
    void trainingDetailsWithoutARecordSaySo();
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
    void todayWeatherShowsWholeDegreesOnlyWhenSynced();
    void calendarPageEditsTheAppKeys();
    void settingsMenuOpensByPointer_data();
    void settingsMenuOpensByPointer();
    void batteryHistoryScrollsBelowTheProfile();
    void batteryHubRowsOpenTheirPages();
    void bluetoothPageUsesAHeartRateStrap();
    void settingsTextStaysInsideTheViewportAtShellScale();
    void nestedEditorsLoadAtMaximumScale();
    void actualWatchfaceHoldOnlyCommitsAfterStationaryPress_data();
    void actualWatchfaceHoldOnlyCommitsAfterStationaryPress();
    void aFacePageFromTheWatchfaceReturnsToIt_data();
    void aFacePageFromTheWatchfaceReturnsToIt();
    void aSidewaysSwipeGoesBackAndNeverPicks_data();
    void aSidewaysSwipeGoesBackAndNeverPicks();
    void wallpaperChangesOnlyAfterSet();
    void aHeldWallpaperIsDeletedOnlyAfterDelete();
    void wallpaperPickerOpensAtTheCurrentPicture();
    void aHeldDragHandleDoesNotGoBack();
    void listsStillScrollAndTapByTouch();
    void strideFaceReadsOnlyTodaysStepsWhileAwake();
    void strideFaceLayouts_data();
    void strideFaceLayouts();
    void strideFaceLoadsInTheCanonicalPickerWithoutHealthRequests();
    void bundledWallpapersCanBeSelected_data();
    void bundledWallpapersCanBeSelected();
    void pureBlackIsTheFirstWallpaperChoice();
    void aFaceColorIsSavedAndShown();
    void lowPowerFaceReadsOnlyTodaysStepsWhileAwake();
    void lowPowerFaceShowsHeartRateAndDimsWhenStale();
    void lowPowerFaceShowsATwelveHourClock_data();
    void lowPowerFaceShowsATwelveHourClock();
    void stepFacesTreatAGapAsUnknownSteps_data();
    void stepFacesTreatAGapAsUnknownSteps();
    void minuteWatchfacesLoad_data();
    void minuteWatchfacesLoad();
    void actualGlanceSwipeReturnsToWatchFaceFromBeginning_data();
    void actualGlanceSwipeReturnsToWatchFaceFromBeginning();
    void everyLauncherReturnsToWatchface_data();
    void everyLauncherReturnsToWatchface();
    void glanceOpensFullDetailAndBackRespectsOrigin();
    void glanceOpensFitnessDirectlyOnTheRequestedPage();
    void settingsDeepLinkNeverShowsTheRootMenuWhileLoading();
    void settingsDeepLinkKeepsBackNavigationAndFallsBackToTheMenu();
    void openPageSurvivesAShortScreenOff();
    void glanceDetailBackLeavesSettingsInsteadOfShowingTheMenu();
    void soundPageNeverLooksDisabledAndAsksForAudioOnlyOnInteraction_data();
    void soundPageNeverLooksDisabledAndAsksForAudioOnlyOnInteraction();
    void soundPageShowsTheLastLevelWhileAudioIsDown();
private:
    void applyScale(
        const QString &text,
        const QString &control,
        const QString &family = {});
    QString readString(const char *method) const;
    QQuickItem *findItem(const char *name) const;
    QQuickItem *createGlanceCard(
        const QVariantMap &glance, qreal width, qreal height);
    QQuickItem *createDetailHost(const QString &body);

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
    m_engine->addImportPath(QStringLiteral(SHELL_TEST_QML_DIR));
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

void TestAdaptiveUi::swipePagesFollowTheSettingAndNotificationsNeverMoveTheReader()
{
    MockConfigurationValue setting;
    setting.setKey(QStringLiteral("/desktop/bolide/swipe-pages"));
    setting.setValue(QStringLiteral("events,notifications"));
    m_engine->rootContext()->setContextProperty(
        QStringLiteral("displayAmbient"), false);

    QQmlComponent locale(m_engine);
    locale.setData("import QtQml 2.2; QtObject { property string changesObserver: \"\" }",
                   QUrl());
    const std::unique_ptr<QObject> localeManager(locale.create());
    m_engine->rootContext()->setContextProperty(
        QStringLiteral("localeManager"), localeManager.get());
    const auto restoreLocale = qScopeGuard([this] {
        m_engine->rootContext()->setContextProperty(
            QStringLiteral("localeManager"), static_cast<QObject *>(nullptr));
    });

    QQmlComponent component(m_engine);
    component.setData(R"qml(
        import QtQuick 2.9
        import "qrc:/qml" as Shell
        import "qrc:/qml/swipepages"

        Shell.PanelsGrid {
            id: grid
            width: 320
            height: 360
            property alias side: side
            property QtObject indicator: QtObject {
                function animate() {}
                function animateFar() {}
            }
            readonly property QtObject leftIndicator: indicator
            readonly property QtObject rightIndicator: indicator
            readonly property QtObject topIndicator: indicator
            readonly property QtObject bottomIndicator: indicator

            Component { id: face; Item { objectName: "face" } }
            Component { id: today; Item { objectName: "events" } }
            Component { id: workout; Item { objectName: "workout" } }
            Component { id: notifications; Shell.NotificationsPanel { objectName: "notifications" } }
            SidePages {
                id: side
                panelsGrid: grid
                events: today
                notifications: notifications
                workout: workout
            }
            function at(column, row) {
                var panel = panels[column + "x" + row]
                return panel ? (panel.objectName || "other") : ""
            }
            Component.onCompleted: {
                addPanel(0, 0, face)
                side.arrange()
            }
        }
    )qml", QUrl::fromLocalFile(QStringLiteral(ADAPTIVE_QML_TEST)));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> grid(
        qobject_cast<QQuickItem *>(component.create()));
    QVERIFY2(grid, qPrintable(component.errorString()));
    grid->setParentItem(m_window->contentItem());

    const auto at = [&](int column, int row = 0) {
        QVariant name;
        QMetaObject::invokeMethod(grid.get(), "at", Q_RETURN_ARG(QVariant, name),
                                  Q_ARG(QVariant, column), Q_ARG(QVariant, row));
        return name.toString();
    };
    const auto go = [&](int column, int row = 0) {
        QMetaObject::invokeMethod(grid.get(), "moveTo", Q_ARG(QVariant, column),
                                  Q_ARG(QVariant, row));
    };
    const auto column = [&] {
        return grid->property("currentHorizontalPos").toInt();
    };
    const auto row = [&] {
        return grid->property("currentVerticalPos").toInt();
    };
    const auto summaryShown = [&]() -> QString {
        QCoreApplication::sendPostedEvents(nullptr, QEvent::DeferredDelete);
        const auto texts = grid->findChildren<QQuickItem *>();
        for (QQuickItem *item : texts) {
            const QString text = item->property("text").toString();
            const QRectF where = item->mapRectToItem(
                grid.get(), QRectF(0, 0, item->width(), item->height()));
            if (text.startsWith(QLatin1String("Message ")) && item->isVisible()
                && QRectF(0, 0, 320, 360).contains(where.center()))
                return text;
        }
        return {};
    };
    const auto message = [](const QString &name) {
        return QVariantMap{{"appName", "Mail"},
                           {"summary", QStringLiteral("Message ") + name},
                           {"body", "Text"},
                           {"timestamp", QDateTime::currentDateTime()}};
    };

    QCOMPARE(at(1), QStringLiteral("events"));
    QCOMPARE(at(-1), QStringLiteral("notifications"));
    QVERIFY(grid->property("toLeftAllowed").toBool());
    QVERIFY(grid->property("toRightAllowed").toBool());

    auto *side = grid->property("side").value<QObject *>();
    auto *model = MockNotificationListModel::s_latest;
    QVERIFY(side && model);
    model->insertRecord(0, message("a"));
    model->insertRecord(0, message("b"));
    QVERIFY(side->property("waitingLeft").toBool());
    QVERIFY(!side->property("waitingRight").toBool());
    QCOMPARE(column(), 0);
    QCOMPARE(at(-2), QStringLiteral("other"));
    QCOMPARE(at(-1, -1), QStringLiteral("other"));

    // Reading the older one while a newer one arrives: still the same text.
    go(-2);
    QCOMPARE(summaryShown(), QStringLiteral("Message a"));
    model->insertRecord(0, message("c"));
    QCOMPARE(column(), -3);
    QCOMPARE(summaryShown(), QStringLiteral("Message a"));

    // Dismissing it shows the next one; dismissing them all, the watchface.
    model->removeRecord(2);
    QCOMPARE(column(), -2);
    QCOMPARE(summaryShown(), QStringLiteral("Message b"));
    go(-2, -1);
    model->removeRecord(1);
    QCOMPARE(row(), 0);
    QCOMPARE(summaryShown(), QStringLiteral("Message c"));
    model->removeRecord(0);
    QCOMPARE(column(), 0);
    QCOMPARE(at(-1), QStringLiteral("notifications"));
    QCOMPARE(at(-2), QString());
    QCOMPARE(at(-1, -1), QString());
    QVERIFY(!side->property("waitingLeft").toBool());

    // One that disappears by itself leaves everybody else where they are.
    model->insertRecord(0, message("d"));
    go(0, 1);
    model->removeRecord(0);
    QCOMPARE(row(), 1);
    go(1);
    model->insertRecord(0, message("e"));
    model->removeRecord(0);
    QCOMPARE(column(), 1);
    go(0);

    // Start workout takes the right swipe; notifications move one further out.
    model->insertRecord(0, message("f"));
    model->insertRecord(0, message("g"));
    setting.setValue(QStringLiteral("events,workout"));
    QCOMPARE(at(1), QStringLiteral("events"));
    QCOMPARE(at(-1), QStringLiteral("workout"));
    QCOMPARE(at(-2), QStringLiteral("notifications"));
    model = MockNotificationListModel::s_latest;
    model->insertRecord(0, message("h"));
    model->insertRecord(0, message("i"));
    QVERIFY(side->property("waitingLeft").toBool());
    QCOMPARE(at(-1), QStringLiteral("workout"));
    QCOMPARE(at(-3), QStringLiteral("other"));
    go(-3);
    QCOMPARE(summaryShown(), QStringLiteral("Message h"));

    // Notifications to the right of the watchface work the same way round.
    setting.setValue(QStringLiteral("notifications,workout"));
    QCOMPARE(column(), 0);
    QCOMPARE(at(-1), QStringLiteral("workout"));
    QCOMPARE(at(-2), QStringLiteral("events"));
    QCOMPARE(at(-3), QString());
    model = MockNotificationListModel::s_latest;
    model->insertRecord(0, message("j"));
    model->insertRecord(0, message("k"));
    QVERIFY(side->property("waitingRight").toBool());
    QCOMPARE(at(2), QStringLiteral("other"));
    go(2);
    QCOMPARE(summaryShown(), QStringLiteral("Message j"));
    setting.setValue(QStringLiteral("events,notifications"));
    QTest::qWait(20);
}

void TestAdaptiveUi::pullDownTilesActAndNeverDimTheScreenByAccident()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    const auto value = [](const char *key) {
        auto setting = std::make_unique<MockConfigurationValue>();
        setting->setKey(QString::fromLatin1(key));
        return setting;
    };
    const auto order = value("/desktop/bolide/quickpanel/slider");
    const auto version = value("/desktop/bolide/quickpanel/layout-version");
    const auto preMute = value("/desktop/bolide/pre-mute-level");
    order->setValue(QStringList{"lockButton", "brightnessToggle", "soundToggle"});
    version->setValue(0);
    preMute->setValue(0);

    QQmlComponent component(m_engine);
    component.setData(R"qml(
        import QtQuick 2.9
        import org.bolide.settings 1.0
        import "qrc:/qml" as Shell
        import "qrc:/qml/desktop.js" as Desktop

        Item {
            id: host
            width: 320
            height: 360
            property var calls: []
            function called(what) { calls = calls.concat([what]) }
            property alias volume: volumeControl.volume
            VolumeControl { id: volumeControl }
            QtObject {
                id: powerdDisplay
                property bool batteryKnown: true
                property int batteryLevel: 77
                property bool chargingVisualActive: false
                property bool serviceAvailable: true
                function requestDisplayOff() { host.called("off") }
            }
            QtObject { id: grid; property int currentVerticalPos: 0 }
            Shell.QuickPanel { }
            Component.onCompleted: {
                Desktop.showBrightness = function() { host.called("brightness") }
                Desktop.coverScreen = function() { host.called("cover") }
            }
            Component.onDestruction: {
                Desktop.showBrightness = null
                Desktop.coverScreen = null
            }
        }
    )qml", QUrl::fromLocalFile(QStringLiteral(ADAPTIVE_QML_TEST)));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    QQuickWindow window;
    window.resize(320, 360);
    window.setColor(Qt::black);
    const std::unique_ptr<QQuickItem> panel(
        qobject_cast<QQuickItem *>(component.create()));
    QVERIFY2(panel, qPrintable(component.errorString()));
    panel->setParentItem(window.contentItem());
    window.show();
    QVERIFY(QTest::qWaitForWindowExposed(&window));

    const auto tile = [&](const QString &icon) -> QQuickItem * {
        QList<QQuickItem *> items{panel.get()};
        for (int i = 0; i < items.size(); ++i) {
            QQuickItem *item = items.at(i);
            items << item->childItems();
            if (item->property("checkable").isValid()
                && item->property("icon").toString() == icon) {
                const QRectF where = item->mapRectToScene(item->boundingRect());
                if (QRectF(0, 0, 320, 360).contains(where))
                    return item;
            }
        }
        return nullptr;
    };
    const auto tap = [&](QQuickItem *item) {
        QTest::mouseClick(
            &window, Qt::LeftButton, Qt::NoModifier,
            item->mapToScene(item->boundingRect().center()).toPoint());
    };

    // First page: mute works and airplane mode is next to it.
    QTRY_VERIFY(tile("ios-sound-indicator-mid"));
    QVERIFY(tile("ios-plane-outline"));
    QVERIFY(tile("ios-settings"));
    QVERIFY(!tile("ios-sunny"));
    QVERIFY(!tile("ios-lock"));
    saveShot(window, "quickpanel-1");
    tap(tile("ios-sound-indicator-mid"));
    QTRY_VERIFY(tile("ios-sound-indicator-mute"));
    QCOMPARE(panel->property("volume").toInt(), 0);
    tap(tile("ios-sound-indicator-mute"));
    QTRY_COMPARE(panel->property("volume").toInt(), 50);
    auto *airplane = tile("ios-plane-outline");
    tap(airplane);
    QTRY_COMPARE(airplane->property("checked").toBool(), true);

    // Second page, by swiping: brightness opens its own page, lock goes dark.
    QTest::mousePress(&window, Qt::LeftButton, Qt::NoModifier, {280, 165});
    for (int x = 270; x >= 40; x -= 20)
        QTest::mouseMove(&window, {x, 165}, 10);
    QTest::mouseRelease(&window, Qt::LeftButton, Qt::NoModifier, {40, 165});
    QTRY_VERIFY(tile("ios-sunny"));
    QTRY_VERIFY(!tile("ios-plane-outline"));
    QTest::qWait(400);
    QVERIFY(tile("ios-lock"));
    saveShot(window, "quickpanel-2");
    tap(tile("ios-sunny"));
    QTRY_COMPARE(panel->property("calls").toStringList(), QStringList{"brightness"});
    tap(tile("ios-lock"));
    QTRY_COMPARE(panel->property("calls").toStringList(),
                 (QStringList{"brightness", "cover", "off"}));

    // The old order was replaced once; a later choice is kept.
    QCOMPARE(order->value().toStringList().value(0), QStringLiteral("soundToggle"));
    QCOMPARE(version->value().toInt(), 2);
    order->setValue(QVariant());
    version->setValue(QVariant());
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
                             "glanceCardSpark", "glanceCardItems"}) {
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

void TestAdaptiveUi::selectedGlanceCardHasAFatBarAndKeepsItsText()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    const QScopedPointer<QQuickItem> card(createGlanceCard(
        sampleGlance(QStringLiteral("Readiness"),
                     QStringLiteral("Ready to train"),
                     QStringLiteral("82")),
        320, 120));
    QVERIFY(card);
    auto *bar = card->findChild<QQuickItem *>(
        QStringLiteral("glanceCardAccent"));
    auto *tint = card->findChild<QQuickItem *>(
        QStringLiteral("glanceCardTint"));
    auto *name = card->findChild<QQuickItem *>(
        QStringLiteral("glanceCardName"));
    QVERIFY(bar && tint && name);

    // A card that is not selected: a bar of the accent colour, no tint.
    QVERIFY(!card->property("selected").toBool());
    const qreal restingWidth = bar->width();
    const QColor accent = bar->property("color").value<QColor>();
    QVERIFY(restingWidth >= 5);
    QVERIFY(!tint->isVisible());
    const qreal nameX = name->mapToItem(card.data(), QPointF()).x();

    card->setProperty("selected", true);
    QVERIFY(bar->width() > restingWidth * 1.5);
    QCOMPARE(bar->property("color").value<QColor>(), accent);
    QVERIFY(tint->isVisible());
    // The text does not move, and still clears the bar.
    QCOMPARE(name->mapToItem(card.data(), QPointF()).x(), nameX);
    QVERIFY(nameX > bar->x() + bar->width());
    verifyCardContentInside(card.data());

    card->setProperty("selected", false);
    QCOMPARE(bar->width(), restingWidth);
    QCOMPARE(bar->property("color").value<QColor>(), accent);
    QVERIFY(!tint->isVisible());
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
                "sparkline": [0, 58, 62, 71, 96, 88, 0, 64, 61, 59, 63, 120,
                              118, 92, 70, 66, 64, 62, 61, 60, 59, 62, 64, 62],
                "sparkMin": 50, "sparkMax": 130,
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
                    return { "state": "ready", "times": [
                        Date.now() - 1000, Date.now() - 2000, null] }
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
    QVERIFY(models.size() >= 20);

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
        // The heart-rate history graph sits inside the card, right of the
        // value, and only a card with history draws it.
        auto *spark = card->findChild<QQuickItem *>(
            QStringLiteral("glanceCardSpark"));
        QVERIFY2(spark, qPrintable(id));
        QCOMPARE(spark->isVisible(),
                 glance.value("spark").type() == QVariant::Map);
        if (spark->isVisible()) {
            QVERIFY2(spark->width() > 0 && spark->height() > 0,
                     qPrintable(id));
            QVERIFY2(spark->x() + spark->width() <= card->width() + 0.5,
                     qPrintable(id));
            QList<QQuickItem *> columns;
            collectNamedItems(spark, QStringLiteral("glanceSparkColumn"),
                              &columns);
            QVERIFY2(!columns.isEmpty(), qPrintable(id));
        }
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
        page, "select",
        Q_ARG(QVariant, QStringLiteral("solid:#10284A"))));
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
    auto *device = QTest::createTouchDevice(QTouchDevice::TouchScreen);
    // Opens the row of a menu that leads to `key`.
    const auto open = [&](QQuickItem *menu, const QString &key) {
        const QVariantList entries = menu->property("entries").toList();
        int row = -1;
        for (int i = 0; i < entries.size(); ++i) {
            if (entries.at(i).toMap().value(QStringLiteral("pageKey")) == key)
                row = i;
        }
        QVERIFY2(row >= 0, qPrintable(key));
        QVERIFY(menu->setProperty("currentIndex", row));
        QTest::qWait(300);
        const QPoint point = menu->mapToScene(
            QPointF(menu->width() / 2, menu->height() / 2)).toPoint();
        if (touch) {
            QTest::touchEvent(m_settingsWindow, device)
                .press(0, point, m_settingsWindow);
            QTest::touchEvent(m_settingsWindow, device)
                .release(0, point, m_settingsWindow);
        } else {
            QTest::mouseClick(m_settingsWindow, Qt::LeftButton,
                             Qt::NoModifier, point);
        }
    };
    const auto layer = [&] {
        return stack->property("currentLayer").value<QObject *>();
    };
    open(list, QStringLiteral("displaysound"));
    QTRY_VERIFY(layer());
    QPointer<QObject> group = layer();
    auto *groupList = group->findChild<QQuickItem *>(
        QStringLiteral("settingsGroupList"));
    QVERIFY(groupList);
    open(groupList, QStringLiteral("display"));
    QTRY_VERIFY(layer() && layer() != group);
    QVERIFY(layer()->findChild<QQuickItem *>(
        QStringLiteral("displayPreferencesFlickable")));

    // Back climbs one level at a time.
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "goBack"));
    QTRY_COMPARE(layer(), group.data());
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "goBack"));
    QTRY_VERIFY(!layer());
}

// Every item below `root` named `name`, by the visual tree: items made by a
// Repeater, a Loader or a ListView are not QObject children of their parent.
static void collectNamed(QQuickItem *root, const QString &name,
                         QList<QQuickItem *> *found)
{
    for (QQuickItem *child : root->childItems()) {
        if (child->objectName() == name)
            found->append(child);
        collectNamed(child, name, found);
    }
}

static QList<QQuickItem *> namedItems(QQuickItem *root, const QString &name)
{
    QList<QQuickItem *> found;
    collectNamed(root, name, &found);
    return found;
}

static QQuickItem *namedItem(QQuickItem *root, const QString &name)
{
    const auto found = namedItems(root, name);
    return found.isEmpty() ? nullptr : found.first();
}

static QList<QQuickItem *> textItems(QQuickItem *root)
{
    QList<QQuickItem *> found;
    for (QQuickItem *child : root->childItems()) {
        if (child->inherits("QQuickText"))
            found.append(child);
        found.append(textItems(child));
    }
    return found;
}

// Visible texts of the page in view whose lines overlap each other, and
// texts that leave the pager. The device showed a title over its bar and a
// footer over a row of day letters, which per-text checks cannot see.
static QStringList textCollisions(QQuickItem *pager)
{
    QStringList out;
    const QRectF view(pager->mapToScene(QPointF(0, 0)),
                      QSizeF(pager->width(), pager->height()));
    struct Line { QString text; QRectF rect; };
    QList<Line> lines;
    for (QQuickItem *item : textItems(pager)) {
        const QString text = item->property("text").toString();
        if (!item->isVisible() || text.isEmpty() || item->opacity() < 0.5)
            continue;
        const qreal w = item->property("contentWidth").toReal();
        const qreal h = item->property("contentHeight").toReal();
        const int align = item->property("horizontalAlignment").toInt();
        qreal x = 0;
        if (align == Qt::AlignHCenter)
            x = (item->width() - w) / 2;
        else if (align == Qt::AlignRight)
            x = item->width() - w;
        const QRectF rect(item->mapToScene(QPointF(x, 0)), QSizeF(w, h));
        if (!rect.intersects(view))
            continue;
        lines.append({text, rect});
    }
    for (int i = 0; i < lines.size(); ++i) {
        const QRectF &a = lines.at(i).rect;
        if (a.top() < view.top() - 1 || a.bottom() > view.bottom() + 1)
            out << QStringLiteral("outside: %1").arg(lines.at(i).text);
        for (int j = i + 1; j < lines.size(); ++j) {
            const QRectF cut = a.intersected(lines.at(j).rect);
            if (cut.width() > 1 && cut.height() > 1) {
                out << QStringLiteral("'%1' over '%2' (%3 px)")
                           .arg(lines.at(i).text, lines.at(j).text)
                           .arg(cut.height());
            }
        }
    }
    return out;
}

// Layout settles on the next frame, so a collision must outlast the retries.
#define VERIFY_NO_COLLISIONS(pager)                                          \
    QTRY_VERIFY2(textCollisions(pager).isEmpty(),                            \
                 qPrintable(textCollisions(pager).join(QStringLiteral("; "))))

// A detail pager inside a 320 x 360 host on top of the test window. `body`
// is QML that goes inside the host Item (see the tests for the contract).
QQuickItem *TestAdaptiveUi::createDetailHost(const QString &body)
{
    QQmlComponent component(m_engine);
    component.setData((QStringLiteral(R"qml(
        import QtQuick 2.9
        import "qrc:/qml/details"
        import "qrc:/qml/details/DetailModel.js" as M
        Item {
            id: host
            width: 320
            height: 360
            z: 1000
            // Plain fields: pageAt runs inside bindings and must not write
            // a property.
            readonly property var stats: ({ "builds": 0, "asked": [] })
            property bool horizontal: false
            property bool days: false
            property int backs: 0
            function samplePages() {
                return [
                    M.page("a", "weather", "HOURLY",
                           M.header("21", "\u00B0C", "Sunny", "Wind 12 km/h"),
                           M.rows([{ "label": "Dew point", "value": "12" },
                                   { "label": "Humidity", "value": "55" }]),
                           "Updated 14:05"),
                    M.page("b", "weather", "NEXT DAYS", null,
                           M.columns([{ "top": "3p", "value": "21" }]), ""),
                    M.emptyPage("c", "weather", "AIR", "No air quality data",
                                "Sync weather from the phone")
                ]
            }
            function pageAt(i) {
                stats.builds++
                stats.asked.push(i)
                return M.page("d" + i, "sun", "DAY " + i,
                              M.header(String(i), "", "", ""),
                              M.textBody("Day " + i, ""), "")
            }
    )qml") + body + QStringLiteral("\n        }\n")).toUtf8(),
        QUrl::fromLocalFile(QStringLiteral(ADAPTIVE_QML_TEST)));
    if (!component.isReady()) {
        qWarning() << component.errorString();
        return nullptr;
    }
    auto *host = qobject_cast<QQuickItem *>(component.create());
    if (!host)
        return nullptr;
    host->setParentItem(m_window->contentItem());
    return host;
}

void TestAdaptiveUi::detailPagerPagesByKeysAndShowsDots()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    const std::unique_ptr<QQuickItem> host(createDetailHost(QStringLiteral(R"qml(
        DetailPager {
            id: pager
            objectName: "pager"
            anchors.fill: parent
            pages: host.samplePages()
            horizontal: host.horizontal
        }
    )qml")));
    QVERIFY(host);
    auto *pager = host->findChild<QQuickItem *>(QStringLiteral("pager"));
    QVERIFY(pager);
    QCOMPARE(pager->property("count").toInt(), 3);
    QCOMPARE(pager->property("currentIndex").toInt(), 0);
    QVERIFY(!pager->property("canGoBackward").toBool());
    QVERIFY(pager->property("canGoForward").toBool());

    // One dot per page, one of them larger (the page that is shown).
    const auto dots = namedItems(pager, QStringLiteral("detailDot"));
    QCOMPARE(dots.size(), 3);
    QVERIFY(dots[0]->width() > dots[1]->width());

    // Vertical detail: Down / Up and PageDown / PageUp move one page and
    // stop at both ends (nothing wraps).
    m_window->requestActivate();
    QTRY_VERIFY(m_window->isActive());
    pager->forceActiveFocus();
    QVERIFY(pager->hasActiveFocus());
    QTest::keyClick(m_window, Qt::Key_Down);
    QCOMPARE(pager->property("currentIndex").toInt(), 1);
    QTest::keyClick(m_window, Qt::Key_PageDown);
    QCOMPARE(pager->property("currentIndex").toInt(), 2);
    QTest::keyClick(m_window, Qt::Key_Down);
    QCOMPARE(pager->property("currentIndex").toInt(), 2);
    QTest::keyClick(m_window, Qt::Key_Up);
    QCOMPARE(pager->property("currentIndex").toInt(), 1);
    QTest::keyClick(m_window, Qt::Key_PageUp);
    QTest::keyClick(m_window, Qt::Key_Up);
    QCOMPARE(pager->property("currentIndex").toInt(), 0);
    // Left / Right belong to the edge back gesture, not to a vertical pager.
    QTest::keyClick(m_window, Qt::Key_Right);
    QCOMPARE(pager->property("currentIndex").toInt(), 0);

    // The shown page is on screen, filling the pager.
    auto *page = namedItem(pager, QStringLiteral("detailPage"));
    QVERIFY(page);
    QCOMPARE(page->width(), 320.0);
    QCOMPARE(page->height(), 360.0);

    // Horizontal detail: Left / Right page, Up / Down do not.
    host->setProperty("horizontal", true);
    pager->forceActiveFocus();
    QTest::keyClick(m_window, Qt::Key_Right);
    QCOMPARE(pager->property("currentIndex").toInt(), 1);
    QTest::keyClick(m_window, Qt::Key_Down);
    QCOMPARE(pager->property("currentIndex").toInt(), 1);
    QTest::keyClick(m_window, Qt::Key_Left);
    QCOMPARE(pager->property("currentIndex").toInt(), 0);
}

void TestAdaptiveUi::detailPagerBuildsOnlyTheShownPage()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    const std::unique_ptr<QQuickItem> host(createDetailHost(QStringLiteral(R"qml(
        DetailPager {
            id: pager
            objectName: "pager"
            anchors.fill: parent
            pageAt: host.pageAt
            pageCount: 400
            showArrows: true
            initialIndex: 12
        }
    )qml")));
    QVERIFY(host);
    auto *pager = host->findChild<QQuickItem *>(QStringLiteral("pager"));
    QVERIFY(pager);
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 12);
    // 400 days exist but only the pages on screen (and the current one,
    // asked for by the pager itself) were ever built.
    const QVariantMap stats = host->property("stats").toMap();
    // No more than the page on screen and its neighbours exist.
    QVERIFY(namedItems(pager, QStringLiteral("detailPage")).size() <= 4);
    QVERIFY2(stats.value("builds").toInt() <= 12,
             qPrintable(QString::number(stats.value("builds").toInt())));
    QVERIFY(stats.value("asked").toList().contains(12));
    // Too many pages for dots; the day arrows take over.
    QVERIFY(!namedItem(pager, QStringLiteral("detailDots"))->isVisible());
}

void TestAdaptiveUi::everyDetailBodyKindFitsTheScreen_data()
{
    QTest::addColumn<QString>("scale");
    for (const QString &scale : {QStringLiteral("standard"),
                                 QStringLiteral("extra-large")})
        QTest::newRow(qPrintable(scale)) << scale;
}

void TestAdaptiveUi::everyDetailBodyKindFitsTheScreen()
{
    QFETCH(QString, scale);
    applyScale(scale, scale,
               scale == QStringLiteral("standard")
                   ? QString() : QStringLiteral("DejaVu Sans"));
    const std::unique_ptr<QQuickItem> host(createDetailHost(QStringLiteral(R"qml(
        property var bar: ({ "track": false, "gaps": true, "marker": 0.4,
            "segments": [{ "from": 0, "to": 0.5, "color": "green", "thick": false },
                         { "from": 0.5, "to": 1, "color": "red", "thick": true }] })
        property var worst: [
            M.page("columns", "weather", "NEXT 5 HOURS",
                   M.header("21", "\u00B0C", "Partly cloudy", "Wind in km/h"),
                   M.columns([
                       { "top": "3p", "value": "21\u00B0", "bottom": "12" },
                       { "top": "4p", "value": "22\u00B0", "bottom": "14" },
                       { "top": "5p", "value": "20\u00B0", "bottom": "9" },
                       { "top": "6p", "value": "19\u00B0", "bottom": "7" },
                       { "top": "7p", "value": "17\u00B0", "bottom": "5" }]),
                   "Updated 14:05"),
            M.page("rows", "weather", "AIR QUALITY",
                   M.header("", "", "", ""),
                   M.rows([
                       { "label": "Dew point", "sub": "Pleasant", "value": "12\u00B0C",
                         "bar": host.bar },
                       { "label": "Humidity", "value": "55%", "bar": host.bar },
                       { "label": "Air quality", "sub": "Moderate", "value": "62",
                         "bar": host.bar },
                       { "label": "UV index", "sub": "Moderate", "value": "5",
                         "bar": host.bar },
                       { "label": "Wind", "value": "12" }]), ""),
            M.page("bars", "steps", "THIS WEEK",
                   M.header("8,412", "steps", "Average", "Goal 10,000"),
                   M.bars([{ "label": "Mon", "value": 8000 },
                           { "label": "Tue", "value": 12000 },
                           { "label": "Wed", "value": 6000 },
                           { "label": "Thu", "value": 9000 },
                           { "label": "Fri", "value": 11000 },
                           { "label": "Sat", "value": 0 },
                           { "label": "Sun", "value": 3000 }],
                          { "max": 12000, "goal": 10000, "showValues": true }),
                   "Estimated from stride"),
            M.page("trend", "vo2max", "10K PREDICTION",
                   M.header("45:53", "", "Last 4 weeks", ""),
                   M.trend([1, 2, 3, 2.5, 3.5],
                           { "labels": ["W1", "W2", "W3", "W4", "Now"],
                             "values": ["46:20", "46:10", "45:58", "46:02", "45:53"] }),
                   ""),
            M.page("dial", "sun", "TODAY",
                   M.header("", "", "", ""),
                   M.dial({ "segments": [
                                { "from": 0, "to": 0.25, "color": "night" },
                                { "from": 0.25, "to": 0.5, "color": "daylight" },
                                { "from": 0.5, "to": 1, "color": "night" }],
                            "marker": 0.4,
                            "centre": { "value": "05:42", "label": "Sunrise" },
                            "legend": [{ "label": "Sunset", "value": "20:31", "color": "daylight" },
                                       { "label": "Civil dusk", "value": "21:05", "color": "civil" },
                                       { "label": "Mountain", "value": "19:48", "color": "night" },
                                       { "label": "Lost", "value": "-43m", "color": "night" }] }),
                   "Today"),
            M.page("strip", "sleep", "SLEEP",
                   M.header("7:42", "h", "Good", "Score 82"),
                   M.strip(host.bar, [
                       { "label": "Deep", "value": "1:20", "color": "stage:deep" },
                       { "label": "Light", "value": "4:10", "color": "stage:light" },
                       { "label": "REM", "value": "1:50", "color": "stage:rem" },
                       { "label": "Awake", "value": "0:22", "color": "stage:awake" }]),
                   "Updated yesterday"),
            M.emptyPage("text", "weather", "HOURLY",
                        "No hourly forecast on this watch",
                        "The phone has to send hourly weather")
        ]
        DetailPager {
            objectName: "pager"
            anchors.fill: parent
            pages: host.worst
        }
    )qml")));
    QVERIFY(host);
    auto *pager = host->findChild<QQuickItem *>(QStringLiteral("pager"));
    QVERIFY(pager);
    const int count = pager->property("count").toInt();
    QCOMPARE(count, 7);

    for (int i = 0; i < count; ++i) {
        QVERIFY(QMetaObject::invokeMethod(
            pager, "goTo", Q_ARG(QVariant, i)));
        QTRY_COMPARE(pager->property("currentIndex").toInt(), i);
        QQuickItem *page = nullptr;
        QTRY_VERIFY_WITH_TIMEOUT(
            (page = [&] {
                for (auto *candidate : namedItems(
                         pager, QStringLiteral("detailPage"))) {
                    const QPointF at = candidate->mapToItem(
                        pager, QPointF(0, 0));
                    if (qAbs(at.x()) < 1 && qAbs(at.y()) < 1)
                        return candidate;
                }
                return static_cast<QQuickItem *>(nullptr);
            }()),
            2000);
        auto *body = namedItem(page, QStringLiteral("detailBody"));
        QVERIFY(body);
        QTRY_VERIFY_WITH_TIMEOUT(
            body->property("item").value<QObject *>(), 2000);
        QTest::qWait(30);
        const QString id = page->property("spec").toMap()
                               .value("id").toString();
        // Everything readable sits inside the page's text area, and no
        // visible text is cut off.
        const QRectF area(
            QPointF(0, 0), QSizeF(page->width(), page->height()));
        for (auto *item : textItems(page)) {
            if (!item->isVisible()
                    || item->property("text").toString().isEmpty())
                continue;
            const QRectF mapped = item->mapRectToItem(
                page, item->boundingRect());
            // A long row label ends in an ellipsis rather than costing the
            // page a row; every other text must show in full.
            QVERIFY2(!item->property("truncated").toBool()
                         || item->objectName() == QLatin1String("detailRowLabel"),
                     qPrintable(QStringLiteral("%1: \"%2\" is cut off")
                                    .arg(id, item->property("text").toString())));
            QVERIFY2(area.adjusted(-0.5, -0.5, 0.5, 0.5).contains(mapped),
                     qPrintable(QStringLiteral("%1: \"%2\" at %3,%4 %5x%6")
                                    .arg(id, item->property("text").toString())
                                    .arg(mapped.x()).arg(mapped.y())
                                    .arg(mapped.width()).arg(mapped.height())));
        }
        VERIFY_NO_COLLISIONS(pager);
    }
}

void TestAdaptiveUi::detailDayArrowsHaveBigHitBoxesAndStepTheDay()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    const std::unique_ptr<QQuickItem> host(createDetailHost(QStringLiteral(R"qml(
        DetailPager {
            objectName: "pager"
            anchors.fill: parent
            pageAt: host.pageAt
            pageCount: 31
            showArrows: true
        }
    )qml")));
    QVERIFY(host);
    auto *pager = host->findChild<QQuickItem *>(QStringLiteral("pager"));
    auto *next = namedItem(pager, QStringLiteral("detailNextArrow"));
    auto *previous = namedItem(pager, QStringLiteral("detailPreviousArrow"));
    QVERIFY(pager && next && previous);

    // Today is the first day: nothing before it.
    QVERIFY(next->isVisible());
    QVERIFY(!previous->isVisible());
    // The watch sleeps before a small target is hit: at least ~15 mm
    // across and ~11 mm tall on the 320 px panel.
    QVERIFY2(next->width() >= 56, qPrintable(QString::number(next->width())));
    QVERIFY2(next->height() >= 40, qPrintable(QString::number(next->height())));

    const QPoint nextAt = next->mapToScene(
        QPointF(next->width() / 2, next->height() / 2)).toPoint();
    QTest::mouseClick(m_window, Qt::LeftButton, {}, nextAt);
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 1);
    QVERIFY(previous->isVisible());
    QTest::mouseClick(m_window, Qt::LeftButton, {}, nextAt);
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 2);
    const QPoint previousAt = previous->mapToScene(
        QPointF(previous->width() / 2, previous->height() / 2)).toPoint();
    QTest::mouseClick(m_window, Qt::LeftButton, {}, previousAt);
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 1);

    // The arrows have their own room; they never sit on the page header.
    auto *header = namedItem(pager, QStringLiteral("detailHeader"));
    QVERIFY(header);
    const QRectF headerRect = header->mapRectToItem(
        pager, header->boundingRect());
    const QRectF previousRect = previous->mapRectToItem(
        pager, previous->boundingRect());
    QVERIFY(!headerRect.intersects(previousRect));

    // The last day: nothing after it.
    QVERIFY(QMetaObject::invokeMethod(pager, "goTo", Q_ARG(QVariant, 30)));
    QTRY_VERIFY(!next->isVisible());
}

void TestAdaptiveUi::horizontalDetailDraggedPastItsFirstPageGoesBack()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    const std::unique_ptr<QQuickItem> host(createDetailHost(QStringLiteral(R"qml(
        DetailPager {
            objectName: "pager"
            anchors.fill: parent
            pages: host.samplePages()
            horizontal: true
            onBackRequested: host.backs++
        }
    )qml")));
    QVERIFY(host);
    auto *pager = host->findChild<QQuickItem *>(QStringLiteral("pager"));
    QVERIFY(pager);

    // A drag to the right on the first page asks to go back.
    QTest::mousePress(m_window, Qt::LeftButton, {}, QPoint(100, 200));
    for (int x = 100; x <= 260; x += 10) {
        QTest::mouseMove(m_window, QPoint(x, 200));
        QTest::qWait(5);
    }
    QTest::mouseRelease(m_window, Qt::LeftButton, {}, QPoint(260, 200));
    QTRY_COMPARE(host->property("backs").toInt(), 1);
    QCOMPARE(pager->property("currentIndex").toInt(), 0);

    // A drag to the left pages on; the same drag on page 2 does not go back.
    QTest::mousePress(m_window, Qt::LeftButton, {}, QPoint(260, 200));
    for (int x = 260; x >= 100; x -= 10) {
        QTest::mouseMove(m_window, QPoint(x, 200));
        QTest::qWait(5);
    }
    QTest::mouseRelease(m_window, Qt::LeftButton, {}, QPoint(100, 200));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 1);
    QTest::mousePress(m_window, Qt::LeftButton, {}, QPoint(100, 200));
    for (int x = 100; x <= 260; x += 10) {
        QTest::mouseMove(m_window, QPoint(x, 200));
        QTest::qWait(5);
    }
    QTest::mouseRelease(m_window, Qt::LeftButton, {}, QPoint(260, 200));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 0);
    QCOMPARE(host->property("backs").toInt(), 1);
}

void TestAdaptiveUi::weatherDetailOpensHourlyDaysAndAirPages()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);

    // The phone's forecast document: hourly from this hour, air readings.
    QJsonArray hourly;
    const qint64 hourStart = QDateTime::currentSecsSinceEpoch() / 3600 * 3600;
    for (int i = 0; i < 12; ++i) {
        hourly.append(QJsonObject{
            {"t", double(hourStart + i * 3600)}, {"id", 800},
            {"tempK", 294.15 + i}, {"windMs", 4}, {"windDeg", 90}});
    }
    const QJsonObject document{
        {"v", 1}, {"updated", double(hourStart)}, {"hourly", hourly},
        {"daily", QJsonArray()},
        {"air", QJsonObject{{"humidityPct", 60}, {"aqi", 30},
                            {"uvIndex", 2}}}};
    MockConfigurationValue forecast;
    forecast.setKey(QStringLiteral("/org/bolideos/weather/forecast"));
    forecast.setValue(QString::fromUtf8(
        QJsonDocument(document).toJson(QJsonDocument::Compact)));
    const auto restore = qScopeGuard([&] { forecast.setValue(QString()); });

    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("weather-detail"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *layer = stack->property("currentLayer").value<QQuickItem *>();
    QVERIFY(layer);
    QCOMPARE(layer->objectName(), QStringLiteral("glanceDetailPage"));

    QQuickItem *pager = nullptr;
    QTRY_VERIFY((pager = namedItem(layer, QStringLiteral("detailPager"))));
    QTRY_COMPARE(pager->property("count").toInt(), 3);
    QCOMPARE(pager->property("currentIndex").toInt(), 0);

    // The first page is the next five hours, one column each.
    QQuickItem *body = nullptr;
    QTRY_VERIFY((body = namedItem(pager, QStringLiteral("detailBody"))));
    QTRY_COMPARE(namedItems(body, QStringLiteral("detailColumn")).size(), 5);

    // Down moves to the days, then to the air page; the dots follow.
    for (int page = 1; page <= 2; ++page) {
    VERIFY_NO_COLLISIONS(pager);
        QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
        QTRY_COMPARE(pager->property("currentIndex").toInt(), page);
    }
    QVERIFY(!pager->property("canGoForward").toBool());
    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!stack->property("currentLayer").value<QObject *>());
}

void TestAdaptiveUi::sunDetailStepsThroughDaysAndTapSetsTheRidge()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);

    MockConfigurationValue latitude, longitude, elevation, horizon;
    latitude.setKey(QStringLiteral("/org/bolideos/location/latitude"));
    longitude.setKey(QStringLiteral("/org/bolideos/location/longitude"));
    elevation.setKey(QStringLiteral("/org/bolideos/location/elevation-m"));
    horizon.setKey(QStringLiteral("/org/bolideos/location/horizon-deg"));
    // Solar noon near the middle of the host's local day, so every time and
    // the day length are real values whatever the host time zone is.
    latitude.setValue(46.5);
    longitude.setValue(QDateTime::currentDateTime().offsetFromUtc() / 240.0);
    elevation.setValue(0);
    horizon.setValue(0);
    const auto restore = qScopeGuard([&] {
        latitude.setValue(1000);
        longitude.setValue(1000);
        elevation.setValue(0);
        horizon.setValue(0);
    });

    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("sun-detail"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *layer = stack->property("currentLayer").value<QQuickItem *>();
    QVERIFY(layer);
    QCOMPARE(layer->objectName(), QStringLiteral("glanceDetailPage"));

    QQuickItem *pager = nullptr;
    QTRY_VERIFY((pager = namedItem(layer, QStringLiteral("detailPager"))));
    // A month of days, opened on today, with the arrow pair instead of dots.
    QTRY_COMPARE(pager->property("count").toInt(), 30);
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 7);
    QVERIFY(pager->property("showArrows").toBool());
    QVERIFY(!pager->property("dotsVisible").toBool());
    QTRY_VERIFY(namedItem(pager, QStringLiteral("detailDial")));
    QTRY_VERIFY(namedItem(pager, QStringLiteral("detailPreviousArrow"))
                    ->isVisible());
    QVERIFY(namedItem(pager, QStringLiteral("detailNextArrow"))->isVisible());

    // A day page shows everything: the ring at least at its smallest, all
    // three legend lines, and the day in the ring centre.
    const auto verifyWholeDay = [&] {
        auto *ring = namedItem(pager, QStringLiteral("detailDial"));
        QVERIFY(ring);
        auto *dial = ring->parentItem();
        QCOMPARE(dial->property("legendShown").toInt(), 3);
        QVERIFY(ring->width() >= dial->property("minimumHeight").toReal());
        QVERIFY(dial->property("centreValueFits").toBool());
        QVERIFY(dial->property("centreLabelFits").toBool());
    };
    QTRY_VERIFY(namedItem(pager, QStringLiteral("detailDialLegend")));
    verifyWholeDay();

    // Every page, whichever order it was created in, lays out like today's:
    // the body starts at the same place, and no legend label is cut short.
    // (A page created beside the current one once kept the room of a header
    // line it no longer showed, which squeezed its legend to two lines.)
    const auto pageBodies = [&] {
        QList<QPair<qreal, qreal>> frames;
        for (auto *page : namedItems(pager, QStringLiteral("detailPage"))) {
            auto *header = namedItem(page, QStringLiteral("detailHeader"));
            auto *body = namedItem(page, QStringLiteral("detailBody"));
            if (!header || !body)
                continue;
            qreal shown = 0;
            for (auto *line : header->childItems()) {
                if (line->isVisible() && line->height() > 0)
                    shown = qMax(shown, line->y() + line->height());
            }
            [&] { QCOMPARE(header->height(), shown); }();
            frames.append({body->y(), body->height()});
        }
        return frames;
    };
    const auto truncatedLabels = [&](QQuickItem *page) {
        QStringList cut;
        std::function<void(QQuickItem *)> walk = [&](QQuickItem *item) {
            if (item->property("truncated").toBool())
                cut << item->property("text").toString();
            for (auto *child : item->childItems())
                walk(child);
        };
        if (auto *legend = namedItem(page, QStringLiteral("detailDialLegend")))
            walk(legend);
        return cut;
    };
    const bool deviceFont = QFontDatabase().hasFamily(
        QStringLiteral("Roboto Condensed"));
    const auto todayFrames = pageBodies();
    QVERIFY(!todayFrames.isEmpty());
    const auto verifyStableFrame = [&] {
        const auto frames = pageBodies();
        QVERIFY(!frames.isEmpty());
        for (const auto &frame : frames) {
            QCOMPARE(frame.first, todayFrames.first().first);
            QCOMPARE(frame.second, todayFrames.first().second);
        }
        // The label widths are the device font's; a wider fallback font on
        // a bare host cuts them short, which says nothing about the layout.
        if (!deviceFont)
            return;
        for (auto *page : namedItems(pager, QStringLiteral("detailPage")))
            QCOMPARE(truncatedLabels(page), QStringList());
    };
    verifyStableFrame();

    // The arrows sit in the page insets: the header starts below the top
    // arrow and the body ends above the bottom one.
    {
        auto *prev = namedItem(pager, QStringLiteral("detailPreviousArrow"));
        auto *next = namedItem(pager, QStringLiteral("detailNextArrow"));
        auto *header = namedItem(pager, QStringLiteral("detailHeader"));
        auto *body = namedItem(pager, QStringLiteral("detailBody"));
        QVERIFY(prev && next && header && body);
        const auto glyphBottom = [](QQuickItem *arrow) {
            return arrow->mapToScene(QPointF(0, arrow->height())).y();
        };
        QVERIFY(header->mapToScene(QPointF(0, 0)).y() >= glyphBottom(prev) - 1);
        QVERIFY(body->mapToScene(QPointF(0, body->height())).y()
                <= next->mapToScene(QPointF(0, 0)).y() + 1);
    }

    // Down (or the arrow) moves to tomorrow, up goes back to today.
    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 8);
    QTest::qWait(300);
    verifyWholeDay();
    verifyStableFrame();
    VERIFY_NO_COLLISIONS(pager);
    for (int day = 9; day <= 11; ++day) {
        QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
        QTRY_COMPARE(pager->property("currentIndex").toInt(), day);
        QTest::qWait(300);
        if (deviceFont)
            verifyWholeDay();
        verifyStableFrame();
    }
    for (int day = 10; day >= 7; --day) {
        QVERIFY(QMetaObject::invokeMethod(pager, "backward"));
        QTRY_COMPARE(pager->property("currentIndex").toInt(), day);
    }
    auto *next = namedItem(pager, QStringLiteral("detailNextArrow"));
    QTest::mouseClick(
        m_settingsWindow, Qt::LeftButton, Qt::NoModifier,
        next->mapToScene(next->boundingRect().center()).toPoint());
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 8);
    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(pager, "backward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 7);

    // A tap on the page steps the ridge angle and the page follows. The
    // dial keeps all three legend lines and drops the caption and footer on
    // a short screen, so the ridge is read from the second legend line.
    const auto secondLine = [&]() -> QString {
        auto *ring = namedItem(pager, QStringLiteral("detailDial"));
        auto *dial = ring ? ring->parentItem() : nullptr;
        const QVariantList legend =
            dial ? dial->property("legend").toList() : QVariantList();
        return legend.size() > 1
            ? legend.at(1).toMap().value(QStringLiteral("label")).toString()
            : QString();
    };
    QTRY_COMPARE(secondLine(), QStringLiteral("Dawn/Dusk"));
    const auto tapPage = [&] {
        QTest::mouseClick(
            m_settingsWindow, Qt::LeftButton, Qt::NoModifier,
            pager->mapToScene(pager->boundingRect().center()).toPoint());
    };
    tapPage();
    QTRY_COMPARE(horizon.value().toInt(), 5);
    QTRY_COMPARE(secondLine(), QStringLiteral("Ridge 5\u00B0"));
    verifyWholeDay();
    tapPage();
    QTRY_COMPARE(horizon.value().toInt(), 10);

    // Swiping right from the edge, like every detail, leaves the screen.
    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!stack->property("currentLayer").value<QObject *>());
}

// A "VO2 detail v1" record as Fitness publishes it on the vo2max glance.
static QVariantMap vo2Record(qint64 nowMs)
{
    const qint64 day = 86400000;
    QVariantList bands;
    const QList<QVariantList> ranges = {
        {"Very poor", 15, 34}, {"Poor", 34, 38}, {"Fair", 38, 43},
        {"Good", 43, 48}, {"Excellent", 48, 53}, {"Superior", 53, 65}};
    for (const QVariantList &r : ranges)
        bands.append(QVariantMap{{"label", r[0]}, {"lo", r[1]}, {"hi", r[2]}});
    QVariantList races;
    QVariantMap trend;
    const QList<QVariantList> raceList = {
        {"5k", "5K", 1282}, {"10k", "10K", 2653},
        {"half", "Half marathon", 5870}, {"marathon", "Marathon", 12300}};
    for (const QVariantList &r : raceList) {
        races.append(QVariantMap{{"id", r[0]}, {"label", r[1]},
                                 {"meters", 5000}, {"sec", r[2]}});
        QVariantList points;
        for (int i = 0; i < 4; ++i) {
            points.append(QVariantMap{
                {"t", double(nowMs - (3 - i) * 7 * day)},
                {"sec", r[2].toInt() + (3 - i) * 20}});
        }
        trend.insert(r[0].toString(), points);
    }
    QVariantList hikes;
    hikes.append(QVariantMap{
        {"t", double(nowMs - 3 * day)}, {"name", "Ridge"},
        {"distanceM", 8200}, {"ascentM", 600}, {"durationSec", 7500},
        {"predictedSec", 7740}, {"deltaSec", -240}});
    const QVariantMap detail{
        {"v", 1}, {"available", true},
        {"vo2", QVariantMap{{"value", 52.4},
                            {"updatedMs", double(nowMs - 5 * day)},
                            {"basisType", "run"},
                            {"basisStartMs", double(nowMs - 5 * day)},
                            {"stale", false}, {"ratingId", "excellent"},
                            {"ratingLabel", "Excellent"},
                            {"bands", bands}}},
        {"predictions", QVariantMap{{"vdot", 52.4}, {"races", races},
                                    {"trend", trend}}},
        {"hikes", hikes}};
    return QVariantMap{{"id", "vo2max"}, {"available", true},
                       {"value", "52"}, {"detail", detail}};
}

void TestAdaptiveUi::vo2DetailPagesSidewaysThroughPredictionsAndHikes()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    m_glanceRegistry.glances = {vo2Record(QDateTime::currentMSecsSinceEpoch())};
    emit m_glanceRegistry.glancesChanged();
    const auto restore = qScopeGuard([&] {
        m_glanceRegistry.glances.clear();
        emit m_glanceRegistry.glancesChanged();
    });

    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("vo2-detail"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *layer = stack->property("currentLayer").value<QQuickItem *>();
    QVERIFY(layer);
    QCOMPARE(layer->objectName(), QStringLiteral("glanceDetailPage"));
    QQuickItem *pager = nullptr;
    QTRY_VERIFY((pager = namedItem(layer, QStringLiteral("detailPager"))));

    // VO2 max, the four races, the last hikes; paged sideways with dots.
    QTRY_COMPARE(pager->property("count").toInt(), 6);
    QVERIFY(pager->property("horizontal").toBool());
    QCOMPARE(pager->property("currentIndex").toInt(), 0);
    QVERIFY(!pager->property("showArrows").toBool());

    const auto shownTexts = [&]() {
        QStringList out;
        for (QQuickItem *text : textItems(pager)) {
            if (text->isVisible())
                out << text->property("text").toString();
        }
        return out;
    };
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("52")));
    QVERIFY(shownTexts().contains(QStringLiteral("Excellent")));
    QVERIFY(namedItem(pager, QStringLiteral("detailStripBar")));

    // Swiping left pages to the 5K prediction with its four-week trend.
    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 1);
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("21:22")));
    // The neighbouring page may be built too; count what is on screen.
    const auto onScreenPoints = [&]() {
        int count = 0;
        for (QQuickItem *point :
             namedItems(pager, QStringLiteral("detailTrendPoint"))) {
            const qreal x = point->mapToScene(
                point->boundingRect().center()).x();
            if (x >= 0 && x <= m_window->width())
                ++count;
        }
        return count;
    };
    QTRY_COMPARE(onScreenPoints(), 4);

    for (int page = 2; page <= 5; ++page) {
    VERIFY_NO_COLLISIONS(pager);
        QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
        QTRY_COMPARE(pager->property("currentIndex").toInt(), page);
    }
    QVERIFY(!pager->property("canGoForward").toBool());
    QTRY_COMPARE(namedItems(pager, QStringLiteral("detailRow")).size(), 1);

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!stack->property("currentLayer").value<QObject *>());
}

void TestAdaptiveUi::vo2DetailWithoutARecordSaysSo()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    QVERIFY(m_glanceRegistry.glances.isEmpty());
    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("vo2-detail"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *layer = stack->property("currentLayer").value<QQuickItem *>();
    QQuickItem *pager = nullptr;
    QTRY_VERIFY((pager = namedItem(layer, QStringLiteral("detailPager"))));
    QTRY_COMPARE(pager->property("count").toInt(), 1);
    bool found = false;
    for (QQuickItem *text : textItems(pager)) {
        if (text->isVisible()
                && text->property("text").toString()
                    == QStringLiteral("No VO2 max yet"))
            found = true;
    }
    QVERIFY(found);
    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!stack->property("currentLayer").value<QObject *>());
}

// A "training detail v1" record as Fitness publishes it on the
// training-status glance.
static QVariantMap trainingRecord(qint64 nowMs)
{
    const qint64 day = 86400000;
    QVariantList last7;
    const QList<int> loads = {0, 62, 0, 88, 40, 0, 120};
    for (int i = 0; i < 7; ++i)
        last7.append(QVariantMap{{"t", double(nowMs - (6 - i) * day)},
                                 {"load", loads[i]}});
    QVariantList week;
    for (int i = 0; i < 7; ++i) {
        QVariantMap point{{"t", double(nowMs - (6 - i) * day)}};
        if (i == 1 || i == 3 || i == 6)
            point.insert("value", 50.0 + i * 0.4);
        week.append(point);
    }
    const QVariantMap targets{{"lowAerobic", 0.6}, {"highAerobic", 0.3},
                              {"anaerobic", 0.1}};
    const QVariantMap detail{
        {"v", 1}, {"available", true},
        {"status", QVariantMap{{"id", "productive"},
                               {"label", "Productive"}}},
        {"load", QVariantMap{{"acute7", 44}, {"chronic28", 38},
                             {"acwr", 1.16}, {"total7", 310},
                             {"optimalLo", 213}, {"optimalHi", 346},
                             {"last7", last7}}},
        {"focus", QVariantMap{{"lowAerobic", 0.45}, {"highAerobic", 0.38},
                              {"anaerobic", 0.17}, {"targets", targets}}},
        {"next", QVariantMap{{"source", "watch"}, {"id", "base"},
                             {"label", "Easy aerobic run"},
                             {"durationMin", 45}}},
        {"recovery", QVariantMap{{"hoursRemaining", 18}, {"totalHours", 36},
                                 {"lastSessionStartMs",
                                  double(nowMs - 5 * 3600000)},
                                 {"lastSessionTrimp", 120},
                                 {"label", "Recovering as expected"}}},
        {"vo2", QVariantMap{{"value", 52.4}, {"ratingLabel", "Excellent"}}},
        {"week", week}};
    return QVariantMap{{"id", "training-status"}, {"available", true},
                       {"value", "Productive"}, {"detail", detail}};
}

void TestAdaptiveUi::trainingDetailPagesVerticallyThroughLoadAndRecovery()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    m_glanceRegistry.glances = {
        trainingRecord(QDateTime::currentMSecsSinceEpoch())};
    emit m_glanceRegistry.glancesChanged();
    const auto restore = qScopeGuard([&] {
        m_glanceRegistry.glances.clear();
        emit m_glanceRegistry.glancesChanged();
    });

    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("training-detail"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *layer = stack->property("currentLayer").value<QQuickItem *>();
    QVERIFY(layer);
    QCOMPARE(layer->objectName(), QStringLiteral("glanceDetailPage"));
    QQuickItem *pager = nullptr;
    QTRY_VERIFY((pager = namedItem(layer, QStringLiteral("detailPager"))));

    // Load focus, VO2 max of the week, 7 day load, recovery: paged downward.
    QTRY_COMPARE(pager->property("count").toInt(), 4);
    QVERIFY(!pager->property("horizontal").toBool());
    QCOMPARE(pager->property("currentIndex").toInt(), 0);

    const auto shownTexts = [&]() {
        QStringList out;
        for (QQuickItem *text : textItems(pager)) {
            if (text->isVisible())
                out << text->property("text").toString();
        }
        return out;
    };
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("45")));
    QVERIFY(shownTexts().contains(QStringLiteral("Easy aerobic run")));
    QVERIFY(shownTexts().contains(QStringLiteral("Low aerobic")));
    QCOMPARE(namedItems(pager, QStringLiteral("detailRow")).size() >= 3,
             true);

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 1);
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("52")));
    QVERIFY(shownTexts().contains(QStringLiteral("Excellent")));

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 2);
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("310")));
    QVERIFY(shownTexts().contains(QStringLiteral("Productive")));

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 3);
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("18")));
    QVERIFY(shownTexts().contains(QStringLiteral("Recovering as expected")));
    QVERIFY(!pager->property("canGoForward").toBool());

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!stack->property("currentLayer").value<QObject *>());
}

void TestAdaptiveUi::trainingEffectDetailPagesAerobicAnaerobicWorkout()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    m_glanceRegistry.glances = {QVariantMap{
        {"id", "training-effect"}, {"available", true}, {"value", "3.4"},
        {"detail", QVariantMap{
             {"v", 1}, {"available", true},
             {"workoutStartMs", double(now - 3 * 3600000)},
             {"workoutName", "Morning run"}, {"workoutType", "run"},
             {"durationSec", 2700}, {"aerobic", 3.4}, {"anaerobic", 1.2},
             {"trimp", 96}, {"minutesAbove85", 12},
             {"minutesAbove90", 3}}}}};
    emit m_glanceRegistry.glancesChanged();
    const auto restore = qScopeGuard([&] {
        m_glanceRegistry.glances.clear();
        emit m_glanceRegistry.glancesChanged();
    });

    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("training-effect-detail"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *layer = stack->property("currentLayer").value<QQuickItem *>();
    QQuickItem *pager = nullptr;
    QTRY_VERIFY((pager = namedItem(layer, QStringLiteral("detailPager"))));
    QTRY_COMPARE(pager->property("count").toInt(), 3);

    const auto shownTexts = [&]() {
        QStringList out;
        for (QQuickItem *text : textItems(pager)) {
            if (text->isVisible())
                out << text->property("text").toString();
        }
        return out;
    };
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("3.4")));
    QVERIFY(shownTexts().contains(QStringLiteral("Improving")));
    QVERIFY(namedItem(pager, QStringLiteral("detailStripBar")));

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 1);
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("1.2")));
    QVERIFY(shownTexts().contains(QStringLiteral("Minor")));

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 2);
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("45:00")));
    QVERIFY(shownTexts().contains(QStringLiteral("96")));
    QVERIFY(!pager->property("canGoForward").toBool());

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!stack->property("currentLayer").value<QObject *>());
}

void TestAdaptiveUi::enduranceDetailPredictsAndListsHikes()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    const auto hike = [&](int daysAgo, const QString &name, double distance,
                          double ascent, double duration, double predicted) {
        return QVariantMap{
            {"t", double(now - daysAgo * 86400000LL)}, {"name", name},
            {"distanceM", distance}, {"ascentM", ascent},
            {"durationSec", duration}, {"predictedSec", predicted},
            {"deltaSec", duration - predicted}};
    };
    m_glanceRegistry.glances = {QVariantMap{
        {"id", "endurance"}, {"available", true}, {"value", "3:03:20"},
        {"valueLeft", "3:03:20"}, {"valueRight", "-4 min"},
        {"detail", QVariantMap{
             {"v", 1}, {"available", true},
             {"course", QVariantMap{
                  {"t", double(now - 3 * 86400000LL)}, {"name", "Ridge"},
                  {"distanceM", 9000}, {"ascentM", 450}}},
             {"predictedSec", 11000}, {"previousSec", 11240},
             {"deltaSec", -240}, {"vo2", 48.3},
             {"hikes", QVariantList{
                  hike(3, "Ridge", 9000, 450, 11240, 11500),
                  hike(9, "Lake", 12000, 300, 12600, 12000)}}}}}};
    emit m_glanceRegistry.glancesChanged();
    const auto restore = qScopeGuard([&] {
        m_glanceRegistry.glances.clear();
        emit m_glanceRegistry.glancesChanged();
    });

    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("endurance-detail"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *layer = stack->property("currentLayer").value<QQuickItem *>();
    QQuickItem *pager = nullptr;
    QTRY_VERIFY((pager = namedItem(layer, QStringLiteral("detailPager"))));
    QTRY_COMPARE(pager->property("count").toInt(), 2);

    const auto shownTexts = [&]() {
        QStringList out;
        for (QQuickItem *text : textItems(pager)) {
            if (text->isVisible())
                out << text->property("text").toString();
        }
        return out;
    };
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("3:03:20")));
    QVERIFY(shownTexts().contains(QStringLiteral("-4 min vs last")));

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 1);
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("3:07:20")));
    QVERIFY(shownTexts().contains(QStringLiteral("3:30:00")));
    QVERIFY(!pager->property("canGoForward").toBool());

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!stack->property("currentLayer").value<QObject *>());
}

void TestAdaptiveUi::lastActivityDetailShowsTheActivityAndItsHistory()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    m_glanceRegistry.glances = {QVariantMap{
        {"id", "recent-activity"}, {"available", true},
        {"value", "15.01 km"}, {"valueLeft", "15.01 km"},
        {"valueRight", "1:10:17"},
        {"detail", QVariantMap{
             {"v", 1}, {"available", true},
             {"workout", QVariantMap{
                  {"startMs", double(now - 3600000)}, {"type", "run"},
                  {"name", "Morning run"}, {"durationSec", 4217},
                  {"distanceM", 15010}, {"paceSecPerKm", 281},
                  {"avgHr", 152}, {"maxHr", 171}, {"calories", 930},
                  {"ascentM", 120}}},
             {"weekly", QVariantMap{{"distanceM", 31000}, {"count", 3}}},
             {"history", QVariantList{QVariantMap{
                  {"startMs", double(now - 3600000)}, {"type", "run"},
                  {"name", "Morning run"}, {"durationSec", 4217},
                  {"distanceM", 15010}, {"avgHr", 152}}}}}}}};
    emit m_glanceRegistry.glancesChanged();
    const auto restore = qScopeGuard([&] {
        m_glanceRegistry.glances.clear();
        emit m_glanceRegistry.glancesChanged();
    });

    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("last-activity-detail"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *layer = stack->property("currentLayer").value<QQuickItem *>();
    QQuickItem *pager = nullptr;
    QTRY_VERIFY((pager = namedItem(layer, QStringLiteral("detailPager"))));
    QTRY_COMPARE(pager->property("count").toInt(), 4);

    const auto shownTexts = [&]() {
        QStringList out;
        for (QQuickItem *text : textItems(pager)) {
            if (text->isVisible())
                out << text->property("text").toString();
        }
        return out;
    };
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("15.01")));
    QVERIFY(shownTexts().contains(QStringLiteral("1:10:17")));
    QVERIFY(shownTexts().contains(QStringLiteral("4:41 /km")));
    QVERIFY(shownTexts().contains(QStringLiteral("31.00 km")));

    // A tap on the page does not leave the detail.
    const int requests = m_fitnessHost.workoutRequests();
    QTest::mouseClick(
        m_settingsWindow, Qt::LeftButton, Qt::NoModifier,
        pager->mapToScene(pager->boundingRect().center()).toPoint());
    QTest::qWait(30);
    QCOMPARE(m_fitnessHost.workoutRequests(), requests);

    VERIFY_NO_COLLISIONS(pager);
    // A real upward swipe pages down, not only forward().
    const QPoint from = pager->mapToScene(
        QPointF(pager->width() / 2, pager->height() * 0.8)).toPoint();
    const QPoint to = pager->mapToScene(
        QPointF(pager->width() / 2, pager->height() * 0.2)).toPoint();
    QTest::mousePress(m_settingsWindow, Qt::LeftButton, Qt::NoModifier, from);
    for (int step = 1; step <= 12; ++step) {
        QTest::mouseMove(
            m_settingsWindow, from + (to - from) * step / 12, 16);
    }
    QTest::mouseRelease(
        m_settingsWindow, Qt::LeftButton, Qt::NoModifier, to, 16);
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 1);
    // One swipe away: the Start workout button, the Workouts page.
    QQuickItem *start = nullptr;
    QTRY_VERIFY((start = namedItem(pager, QStringLiteral("detailButton"))));
    VERIFY_NO_COLLISIONS(pager);
    QTest::qWait(300);
    QTest::mouseClick(
        m_settingsWindow, Qt::LeftButton, Qt::NoModifier,
        start->mapToScene(start->boundingRect().center()).toPoint());
    QTRY_COMPARE(m_fitnessHost.workoutRequests(), requests + 1);

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 2);
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("Morning run")));
    QVERIFY(shownTexts().contains(QStringLiteral("HISTORY")));

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 3);
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("152 bpm")));
    QVERIFY(shownTexts().contains(QStringLiteral("930 kcal")));
    QVERIFY(!pager->property("canGoForward").toBool());

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!stack->property("currentLayer").value<QObject *>());
}

void TestAdaptiveUi::stepsDetailPagesTodayWeekAndDistance()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    const QDate today = QDate::currentDate();
    const auto dayMs = [&](int back) {
        return double(QDateTime(today.addDays(-back), QTime(0, 0))
                          .toMSecsSinceEpoch());
    };
    QVariantList hours, week, distance;
    const QDateTime now = QDateTime::currentDateTime();
    for (int i = 0; i < 12; ++i) {
        const QDateTime t(now.date(), QTime(now.time().hour(), 0));
        hours << QVariantMap{
            {"t", double(t.addSecs(-3600 * (11 - i)).toMSecsSinceEpoch())},
            {"steps", 100}, {"total", 100 * (i + 1)}};
    }
    for (int i = 6; i >= 0; --i) {
        const int steps = 4000 + 1500 * (6 - i);
        week << QVariantMap{{"t", dayMs(i)}, {"steps", steps},
                            {"goal", 7500}, {"goalMet", steps >= 7500}};
        distance << QVariantMap{{"t", dayMs(i)}, {"meters", steps * 0.72},
                                {"source", "stride"}};
    }
    m_glanceRegistry.glances = {QVariantMap{
        {"id", "steps"}, {"available", true}, {"value", "1200"},
        {"goal", 7500},
        {"detail", QVariantMap{
             {"v", 1}, {"available", true},
             {"today", QVariantMap{{"steps", 1200}, {"goal", 7500},
                                   {"goalSource", "default"},
                                   {"progress", 0.16}}},
             {"last12h", hours}, {"week", week},
             {"weekAvgSteps", 7000}, {"distanceWeek", distance},
             {"weekAvgDistanceM", 5040}, {"strideM", 0.72},
             {"strideSource", "height"}}}}};
    emit m_glanceRegistry.glancesChanged();
    const auto restore = qScopeGuard([&] {
        m_glanceRegistry.glances.clear();
        emit m_glanceRegistry.glancesChanged();
    });

    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("steps-detail"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *layer = stack->property("currentLayer").value<QQuickItem *>();
    QQuickItem *pager = nullptr;
    QTRY_VERIFY((pager = namedItem(layer, QStringLiteral("detailPager"))));
    QTRY_COMPARE(pager->property("count").toInt(), 3);

    const auto shownTexts = [&]() {
        QStringList out;
        for (QQuickItem *text : textItems(pager)) {
            if (text->isVisible())
                out << text->property("text").toString();
        }
        return out;
    };
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("1,200")));
    QVERIFY(shownTexts().contains(QStringLiteral("/ 7,500")));
    QVERIFY(shownTexts().contains(QStringLiteral("Last 12 hours")));
    VERIFY_NO_COLLISIONS(pager);

    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 1);
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("7,000")));
    QTRY_VERIFY(namedItem(pager, QStringLiteral("detailGoalLine")));
    VERIFY_NO_COLLISIONS(pager);

    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 2);
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("5.0")));
    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(!pager->property("canGoForward").toBool());

    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!stack->property("currentLayer").value<QObject *>());
}

void TestAdaptiveUi::heartRateDetailPagesNowAndWeek()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    const QDate today = QDate::currentDate();
    const QDateTime now = QDateTime::currentDateTime();
    QVariantList readings, week;
    for (int i = 0; i < 12; ++i) {
        readings << QVariantMap{
            {"t", double(now.addSecs(-3600 * i - 600).toMSecsSinceEpoch())},
            {"avg", 60 + i}, {"min", 58 + i}, {"max", 64 + i}};
    }
    for (int i = 6; i >= 0; --i) {
        const double t0 =
            double(QDateTime(today.addDays(-i), QTime(0, 0)).toMSecsSinceEpoch());
        week << QVariantMap{{"t", t0}, {"min", 47 + i}, {"max", 130},
                            {"avg", 70}, {"resting", 49 + i % 3}};
    }
    m_glanceRegistry.glances = {QVariantMap{
        {"id", "heart-rate"}, {"available", true}, {"value", "62"},
        {"unit", "bpm"},
        {"detail", QVariantMap{
             {"v", 1}, {"available", true},
             {"last", QVariantMap{{"bpm", 62},
                                  {"tMs", double(now.addSecs(-300)
                                                     .toMSecsSinceEpoch())},
                                  {"ageMin", 5}}},
             {"last12h", readings},
             {"min12", 58}, {"max12", 75}, {"min24", 47}, {"max24", 131},
             {"week", week}, {"restingAvg7", 50}}}}};
    emit m_glanceRegistry.glancesChanged();
    const auto restore = qScopeGuard([&] {
        m_glanceRegistry.glances.clear();
        emit m_glanceRegistry.glancesChanged();
    });

    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("heart-rate-detail"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *layer = stack->property("currentLayer").value<QQuickItem *>();
    QQuickItem *pager = nullptr;
    QTRY_VERIFY((pager = namedItem(layer, QStringLiteral("detailPager"))));
    QTRY_COMPARE(pager->property("count").toInt(), 2);

    const auto shownTexts = [&]() {
        QStringList out;
        for (QQuickItem *text : textItems(pager)) {
            if (text->isVisible())
                out << text->property("text").toString();
        }
        return out;
    };
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("62")));
    QVERIFY(shownTexts().contains(QStringLiteral("Last 12 hours")));
    QTRY_VERIFY(namedItem(pager, QStringLiteral("detailTrendLine")));

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 1);
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("50")));
    QVERIFY(shownTexts().contains(QStringLiteral("7-day avg. resting")));
    QVERIFY(!pager->property("canGoForward").toBool());

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!stack->property("currentLayer").value<QObject *>());
}

void TestAdaptiveUi::sleepDetailPagesNightPhasesAverageAndScore()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    const QDate today = QDate::currentDate();
    const auto ms = [&](int daysBack, int hour, int minute) {
        return double(QDateTime(today.addDays(-daysBack), QTime(hour, minute))
                          .toMSecsSinceEpoch());
    };
    const auto run = [&](double from, double to, int stage) {
        return QVariantMap{{"startMs", from}, {"endMs", to}, {"stage", stage}};
    };
    QVariantList timeline;
    timeline << run(ms(1, 22, 50), ms(1, 23, 0), 0)
             << run(ms(1, 23, 0), ms(0, 1, 30), 2)
             << run(ms(0, 1, 30), ms(0, 4, 0), 1)
             << run(ms(0, 4, 0), ms(0, 5, 30), 3)
             << run(ms(0, 5, 30), ms(0, 6, 20), 1);
    QVariantList components;
    for (const char *id : {"duration", "efficiency", "deep", "rem", "waso",
                           "consistency"}) {
        components << QVariantMap{{"id", id}, {"weight", 0.1}, {"value", 0.8},
                                  {"available", true}};
    }
    m_glanceRegistry.glances = {QVariantMap{
        {"id", "sleep"}, {"available", true}, {"score", 90},
        {"durationMinutes", 404},
        {"detail", QVariantMap{
             {"v", 1}, {"available", true},
             {"night", QVariantMap{
                  {"startMs", ms(1, 22, 50)}, {"endMs", ms(0, 6, 20)},
                  {"totalMin", 404}, {"inBedMin", 450}, {"deepMin", 95},
                  {"lightMin", 216}, {"remMin", 93}, {"awakeMin", 10},
                  {"score", 90}, {"scoreLabel", "Excellent"},
                  {"restfulnessLabel", "Calm Sleep"}}},
             {"components", components},
             {"timeline", timeline}, {"hasTimeline", true},
             {"averages", QVariantMap{
                  {"nights", 5}, {"totalMin", 410}, {"deepMin", 80},
                  {"lightMin", 220}, {"remMin", 95}, {"awakeMin", 15}}}}}}};
    emit m_glanceRegistry.glancesChanged();
    const auto restore = qScopeGuard([&] {
        m_glanceRegistry.glances.clear();
        emit m_glanceRegistry.glancesChanged();
    });

    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("sleep-detail"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *layer = stack->property("currentLayer").value<QQuickItem *>();
    QQuickItem *pager = nullptr;
    QTRY_VERIFY((pager = namedItem(layer, QStringLiteral("detailPager"))));
    QTRY_COMPARE(pager->property("count").toInt(), 4);

    const auto shownTexts = [&]() {
        QStringList out;
        for (QQuickItem *text : textItems(pager)) {
            if (text->isVisible())
                out << text->property("text").toString();
        }
        return out;
    };
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("6h 44m")));
    // The score and its quality stay; the restfulness line is the first to
    // give way when the page cannot hold everything at this text size.
    QVERIFY(shownTexts().contains(QStringLiteral("Score 90 \u00b7 Excellent")));
    QVERIFY(shownTexts().contains(QStringLiteral("Deep")));
    QTRY_VERIFY(namedItem(pager, QStringLiteral("detailStripBar")));

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 1);
    QTRY_VERIFY(namedItem(pager, QStringLiteral("detailHypnogramPlot")));
    QList<QQuickItem *> blocks;
    collectNamedItems(pager, QStringLiteral("detailHypnogramBlock"), &blocks);
    QVERIFY(blocks.size() >= 4);
    QVERIFY(shownTexts().contains(QStringLiteral("Awake")));
    // The chart and its clock labels stay inside the panel.
    QQuickItem *clockLabel = namedItem(
        pager, QStringLiteral("detailHypnogramLabel"));
    QVERIFY(clockLabel);
    const QPointF labelEnd = clockLabel->mapToScene(
        QPointF(clockLabel->width(), clockLabel->height()));
    QVERIFY(labelEnd.y() <= m_window->height());
    QVERIFY(labelEnd.x() <= m_window->width());

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 2);
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("6h 50m")));
    QVERIFY(shownTexts().contains(QStringLiteral("Average of 5 nights")));

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 3);
    // The footnote naming the formula is the first line to go when the
    // components need the room; the score, its quality and the bars stay.
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("Excellent")));
    QVERIFY(shownTexts().contains(QStringLiteral("Dur")));
    QVERIFY(!pager->property("canGoForward").toBool());

    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!stack->property("currentLayer").value<QObject *>());
}

void TestAdaptiveUi::caloriesDetailPagesTodayAndWeek()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    const QDate today = QDate::currentDate();
    QVariantList week;
    const int active[] = {180, 520, 640, 300, 760, 900, 21};
    for (int i = 6; i >= 0; --i) {
        week << QVariantMap{
            {"t", double(QDateTime(today.addDays(-i), QTime(0, 0))
                             .toMSecsSinceEpoch())},
            {"active", active[6 - i]}};
    }
    m_glanceRegistry.glances = {QVariantMap{
        {"id", "calories"}, {"available", true}, {"value", "1109"},
        {"unit", "kcal"}, {"goal", 1824},
        {"detail", QVariantMap{
             {"v", 1}, {"available", true},
             {"today", QVariantMap{{"total", 1109}, {"rest", 1088},
                                   {"active", 21}, {"projectedTotal", 1824},
                                   {"projectedActive", 60}, {"bmr", 1700},
                                   {"bmrFormula", "mifflin-st-jeor"}}},
             {"week", week}, {"weekAvgActive", 451}}}}};
    emit m_glanceRegistry.glancesChanged();
    const auto restore = qScopeGuard([&] {
        m_glanceRegistry.glances.clear();
        emit m_glanceRegistry.glancesChanged();
    });

    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("calories-detail"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *layer = stack->property("currentLayer").value<QQuickItem *>();
    QQuickItem *pager = nullptr;
    QTRY_VERIFY((pager = namedItem(layer, QStringLiteral("detailPager"))));
    QTRY_COMPARE(pager->property("count").toInt(), 2);

    const auto shownTexts = [&]() {
        QStringList out;
        for (QQuickItem *text : textItems(pager)) {
            if (text->isVisible())
                out << text->property("text").toString();
        }
        return out;
    };
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("1,109")));
    QVERIFY(shownTexts().contains(QStringLiteral("Projected total")));
    QVERIFY(shownTexts().contains(QStringLiteral("1,824")));
    QTRY_VERIFY(namedItem(pager, QStringLiteral("detailStripBar")));
    VERIFY_NO_COLLISIONS(pager);

    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 1);
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("451")));
    QVERIFY(shownTexts().contains(QStringLiteral("Active calories")));
    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(!pager->property("canGoForward").toBool());

    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!stack->property("currentLayer").value<QObject *>());
}

void TestAdaptiveUi::readinessDetailPagesNumberAndWhatItIsMadeOf()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    const double now = double(QDateTime::currentMSecsSinceEpoch());
    m_glanceRegistry.glances = {QVariantMap{
        {"id", "training-readiness"}, {"available", true}, {"value", "71"},
        {"detail", QVariantMap{
             {"v", 1}, {"available", true}, {"score", 71},
             {"id", "moderate"}, {"label", "Moderate"}, {"charge", 82},
             {"drain", QVariantMap{{"training", 6.5}, {"awake", 4.5}}},
             {"components", QVariantList{
                  QVariantMap{{"id", "sleep"}, {"weight", 0.45},
                              {"value", 0.82}, {"available", true}},
                  QVariantMap{{"id", "recovery"}, {"weight", 0.25},
                              {"value", 0.9}, {"available", true}},
                  QVariantMap{{"id", "load"}, {"weight", 0.15},
                              {"value", 0.7}, {"available", true}},
                  QVariantMap{{"id", "resting-hr"}, {"weight", 0.15},
                              {"value", 0}, {"available", false}}}},
             {"inputs", QVariantMap{
                  {"sleepScore", 82}, {"recoveryHours", 12.4},
                  {"acwr", 1.05}, {"todayTrimp", 26}, {"hoursAwake", 3}}},
             {"nightEndMs", now - 3 * 3600000.0},
             {"updatedMs", now - 300000.0}}}}};
    emit m_glanceRegistry.glancesChanged();
    const auto restore = qScopeGuard([&] {
        m_glanceRegistry.glances.clear();
        emit m_glanceRegistry.glancesChanged();
    });

    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("readiness-detail"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *layer = stack->property("currentLayer").value<QQuickItem *>();
    QQuickItem *pager = nullptr;
    QTRY_VERIFY((pager = namedItem(layer, QStringLiteral("detailPager"))));
    QTRY_COMPARE(pager->property("count").toInt(), 2);

    const auto shownTexts = [&]() {
        QStringList out;
        for (QQuickItem *text : textItems(pager)) {
            if (text->isVisible())
                out << text->property("text").toString();
        }
        return out;
    };
    QTRY_VERIFY(shownTexts().contains(QStringLiteral("71")));
    QVERIFY(shownTexts().contains(QStringLiteral("Moderate")));
    QTRY_VERIFY(namedItem(pager, QStringLiteral("detailStripBar")));
    VERIFY_NO_COLLISIONS(pager);

    QVERIFY(QMetaObject::invokeMethod(pager, "forward"));
    QTRY_COMPARE(pager->property("currentIndex").toInt(), 1);
    QVERIFY(!pager->property("canGoForward").toBool());
    VERIFY_NO_COLLISIONS(pager);

    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!stack->property("currentLayer").value<QObject *>());
}

void TestAdaptiveUi::trainingDetailsWithoutARecordSaySo()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    QVERIFY(m_glanceRegistry.glances.isEmpty());
    const int publisherRequests = m_fitnessHost.publisherRequests();
    const QList<QPair<QString, QString>> routes = {
        {"training-detail", "No training data yet"},
        {"training-effect-detail", "No training effect yet"},
        {"endurance-detail", "No hikes yet"},
        {"last-activity-detail", "No activity yet"},
        {"steps-detail", "No steps yet"},
        {"heart-rate-detail", "No heart rate yet"},
        {"sleep-detail", "No sleep yet"},
        {"calories-detail", "No calories yet"},
        {"readiness-detail", "No readiness yet"}};
    int opened = 0;
    for (const auto &route : routes) {
        QVERIFY(QMetaObject::invokeMethod(
            m_settingsRoot, "openPage", Q_ARG(QVariant, route.first)));
        QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
        auto *layer = stack->property("currentLayer").value<QQuickItem *>();
        QQuickItem *pager = nullptr;
        QTRY_VERIFY((pager = namedItem(layer, QStringLiteral("detailPager"))));
        // Last activity also offers Start workout.
        QTRY_COMPARE(pager->property("count").toInt(),
                     route.first == QLatin1String("last-activity-detail") ? 2 : 1);
        bool found = false;
        for (QQuickItem *text : textItems(pager)) {
            if (text->isVisible()
                    && text->property("text").toString() == route.second)
                found = true;
        }
        QVERIFY2(found, qPrintable(route.first));
        VERIFY_NO_COLLISIONS(pager);
        // Nothing is published right after boot: each detail asks Fitness
        // to start publishing, once, because the user opened it.
        ++opened;
        QTRY_COMPARE(m_fitnessHost.publisherRequests(),
                     publisherRequests + opened);
        QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
        QTRY_VERIFY(!stack->property("currentLayer").value<QObject *>());
    }
}

void TestAdaptiveUi::sunDetailWithoutLocationExplainsWhatIsMissing()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    QVERIFY(stack);
    MockConfigurationValue latitude, longitude;
    latitude.setKey(QStringLiteral("/org/bolideos/location/latitude"));
    longitude.setKey(QStringLiteral("/org/bolideos/location/longitude"));
    latitude.setValue(1000);
    longitude.setValue(1000);

    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("sun-detail"))));
    QTRY_VERIFY(stack->property("currentLayer").value<QObject *>());
    auto *layer = stack->property("currentLayer").value<QQuickItem *>();
    QQuickItem *pager = nullptr;
    QTRY_VERIFY((pager = namedItem(layer, QStringLiteral("detailPager"))));
    QTRY_VERIFY(namedItem(pager, QStringLiteral("detailBody")));
    QVERIFY(!namedItem(pager, QStringLiteral("detailDial")));
    bool found = false;
    for (QQuickItem *text : textItems(pager)) {
        if (text->isVisible() && text->property("text").toString()
                == QStringLiteral("No town set"))
            found = true;
    }
    QVERIFY(found);
    VERIFY_NO_COLLISIONS(pager);
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!stack->property("currentLayer").value<QObject *>());
}

void TestAdaptiveUi::aTownTypedOnTheKeysSetsTheZoneAndTheSun_data()
{
    QTest::addColumn<bool>("round");
    QTest::newRow("square") << false;
    QTest::newRow("round") << true;
}

void TestAdaptiveUi::aTownTypedOnTheKeysSetsTheZoneAndTheSun()
{
    QFETCH(bool, round);
    applyScale(QStringLiteral("extra-large"), QStringLiteral("extra-large"));
    s_deviceSpecs->setHasRoundScreen(round);
    auto *stack = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("settingsLayerStack"));
    const auto top = [stack] {
        return stack->property("currentLayer").value<QQuickItem *>();
    };
    const auto setting = [](const char *name) {
        auto value = std::make_unique<MockConfigurationValue>();
        value->setKey(QStringLiteral("/org/bolideos/location/")
                      + QLatin1String(name));
        return value;
    };
    const auto name = setting("name"), region = setting("region"),
               latitude = setting("latitude"), longitude = setting("longitude");
    name->setValue(QString());
    region->setValue(QString());
    latitude->setValue(1000);
    longitude->setValue(1000);
    MockDateTimeSettings zone;
    zone.setTimezone(QStringLiteral("Europe/London"));

    // The Sun without a place leads to the towns.
    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("sun-detail"))));
    QTRY_VERIFY(top());
    QQuickItem *sun = top();
    QTRY_VERIFY(namedItem(sun, QStringLiteral("detailBody")));
    QVERIFY(QMetaObject::invokeMethod(
        sun, "perform", Q_ARG(QVariant, QStringLiteral("town"))));
    QTRY_VERIFY(top() != sun);
    auto *towns = top()->findChild<TownSearch *>();
    QVERIFY(towns);
    towns->setProperty("source", QStringLiteral(TOWNS_TSV));

    const auto tap = [this](QQuickItem *item) {
        QTest::mouseClick(m_settingsWindow, Qt::LeftButton, {},
            item->mapToScene(QPointF(item->width() / 2, item->height() / 2))
                .toPoint());
    };
    const auto named = [&](const char *name) {
        return namedItem(top(), QLatin1String(name));
    };
    const auto write = [&](const char *letters) {
        for (const char *letter = letters; *letter; ++letter) {
            auto *key = namedItem(top(), QStringLiteral("key_")
                                             + QLatin1Char(*letter));
            QVERIFY(key);
            tap(key);
        }
    };
    const auto text = [&](const char *name) {
        auto *item = named(name);
        return item ? item->property("text").toString() : QString();
    };
    QTRY_VERIFY(top()->findChild<QObject *>(QStringLiteral("townPicker"))
                    ->property("towns").toList().size() > 0);
    saveShot(*m_settingsWindow, QStringLiteral("towns-first-%1").arg(round));
    // The box is below the edge that the closing swipe starts at.
    auto *box = named("townBox");
    QTRY_VERIFY(box->mapToScene(QPointF(0, 0)).y() >= m_settingsWindow->height() / 10);
    QVERIFY(box->height() >= 48);

    // What is not a town is said so, on the keyboard and behind it.
    tap(box);
    QTRY_VERIFY(named("keyboard")->isVisible());
    write("qqq");
    QTRY_VERIFY(named("keyboardNoChoice")->isVisible());
    tap(named("keyboard_done"));
    QVERIFY(!named("keyboard")->isVisible());
    QCOMPARE(text("townBoxText").toLower(), QStringLiteral("qqq"));
    QCOMPARE(named("townPicker")->property("towns").toList().size(), 0);

    // Done lists more towns than the two that the keyboard offers, and
    // Cancel keeps what was there.
    tap(box);
    for (int letter = 0; letter < 3; ++letter)
        tap(named("keyboard_back"));
    write("sea");
    tap(named("keyboard_cancel"));
    QVERIFY(!named("keyboard")->isVisible());
    QCOMPARE(text("townBoxText").toLower(), QStringLiteral("qqq"));
    tap(box);
    for (int letter = 0; letter < 3; ++letter)
        tap(named("keyboard_back"));
    write("spring");
    saveShot(*m_settingsWindow, QStringLiteral("towns-typed-%1").arg(round));
    tap(named("keyboard_done"));
    QVERIFY(!named("keyboard")->isVisible());
    QCOMPARE(text("townBoxText").toLower(), QStringLiteral("spring"));
    QVERIFY(named("townPicker")->property("towns").toList().size() > 5);
    saveShot(*m_settingsWindow, QStringLiteral("towns-found-%1").arg(round));

    // It goes on from there, and a tap on an offered town takes it.
    tap(box);
    for (int letter = 0; letter < 6; ++letter)
        tap(named("keyboard_back"));
    write("seat");
    VERIFY_NO_COLLISIONS(named("keyboard"));
    tap(named("keyboard_chip0"));

    QCOMPARE(zone.timezone(), QStringLiteral("America/Los_Angeles"));
    QCOMPARE(name->value().toString(), QStringLiteral("Seattle"));
    QCOMPARE(region->value().toString(), QStringLiteral("Washington, United States"));
    QCOMPARE(qRound(latitude->value().toDouble()), 48);
    QCOMPARE(qRound(longitude->value().toDouble()), -122);
    // Back where it was asked for, with the Sun of that town.
    QTRY_COMPARE(top(), sun);
    QTRY_VERIFY(namedItem(sun, QStringLiteral("detailDial")));
    saveShot(*m_settingsWindow, QStringLiteral("towns-sun-%1").arg(round));

    // The town is what the page offers first the next time.
    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPage",
        Q_ARG(QVariant, QStringLiteral("timezone"))));
    QTRY_VERIFY(top() != sun);
    top()->findChild<TownSearch *>()->setProperty(
        "source", QStringLiteral(TOWNS_TSV));
    auto *picker = namedItem(top(), QStringLiteral("townPicker"));
    QTRY_VERIFY(picker->property("towns").toList().size() > 5);
    QCOMPARE(picker->property("towns").toList().at(0).toMap()
                 .value(QStringLiteral("name")).toString(),
             QStringLiteral("Seattle"));

    s_deviceSpecs->setHasRoundScreen(false);
    latitude->setValue(1000);
    longitude->setValue(1000);
    name->setValue(QString());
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
        "quickpanel", "swipepages", "buttons", "time", "date", "timezone", "language",
        "bluetooth", "phonesync", "display", "sound", "nightstand",
        "nightstandwatchface", "units", "calendar", "glances",
        "wallpaper", "watchface", "launcher", "usb", "power",
        "powermanager", "workoutpower", "health", "weather-detail", "sun-detail", "vo2-detail",
        "training-detail", "training-effect-detail", "endurance-detail", "last-activity-detail", "steps-detail", "heart-rate-detail", "sleep-detail", "calories-detail", "readiness-detail", "about",
        "theme"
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

    // Off screen, nothing of the calendar or notifications is loaded and
    // the Fitness runtime is not asked to start.
    const int loadsBefore = s_sourceLoads;
    const int scheduledBefore = m_fitnessHost.scheduledRefreshes();
    const int cancelledBefore = m_fitnessHost.cancelledRefreshes();
    QTest::qWait(60);
    QVERIFY(!glanceList->property("everShown").toBool());
    QCOMPARE(s_sourceLoads, loadsBefore);
    QCOMPARE(m_fitnessHost.scheduledRefreshes(), scheduledBefore);

    // The first visit loads exactly the sources a glance of the list uses.
    host->setProperty("currentVerticalPos", 1);
    QTRY_VERIFY(glanceList->property("everShown").toBool());
    QTRY_COMPARE(s_sourceLoads, loadsBefore + 2);

    // The Fitness cards (Steps, Heart Rate, ...) have no other publisher
    // after boot, so each visit schedules the host's deferred runtime
    // start; leaving the page cancels it.
    QCOMPARE(m_fitnessHost.scheduledRefreshes(), scheduledBefore + 1);
    host->setProperty("currentVerticalPos", 0);
    QCOMPARE(m_fitnessHost.cancelledRefreshes(), cancelledBefore + 1);
    host->setProperty("currentVerticalPos", 1);
    QCOMPARE(m_fitnessHost.scheduledRefreshes(), scheduledBefore + 2);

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
    // Notifications show only a count of today's entries, no list.
    QTRY_COMPARE(glanceOf(visible.at(4)).value("textLeft").toString(),
                 QStringLiteral("3 today"));
    QVERIFY(glanceOf(visible.at(4)).value("items").toList().isEmpty());
    QCOMPARE(glanceOf(visible.at(5)).value("id").toString(),
             QStringLiteral("edit"));

    // The card at the middle of the list is the selected one: the first at
    // the top of the list, the following ones while scrolling, the Edit row
    // at the bottom.
    const auto selectedOf = [](QQuickItem *loader) {
        auto *card = loader->property("item").value<QObject *>();
        return card && card->property("selected").toBool();
    };
    const auto selectedCards = [&]() {
        QList<int> indexes;
        const auto all = cards();
        for (int i = 0; i < all.size(); ++i) {
            if (selectedOf(all.at(i)))
                indexes.append(i);
        }
        return indexes;
    };
    QTRY_COMPARE(selectedCards(), QList<int>{0});
    glanceList->setProperty("contentY", visible.at(1)->y());
    QTRY_COMPARE(selectedCards(), QList<int>{2});
    glanceList->setProperty("contentY", glanceList->property("contentHeight")
        .toReal() - glanceList->height());
    QTRY_COMPARE(selectedCards(), QList<int>{5});
    glanceList->setProperty("contentY", 0);
    QTRY_COMPARE(selectedCards(), QList<int>{0});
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
        {{"filePath", "/usr/share/applications/asteroid-alarmclock.desktop"},
         {"title", "Alarm Clock"}},
    };
    const QDateTime now = QDateTime::currentDateTime();
    // Three alarms that are on, at 3, 7 and 11 hours from now (so which one
    // is soonest does not depend on the second the test runs in), one off.
    const auto alarmAt = [&](int hours, const QString &days, bool enabled) {
        const QDateTime at = now.addSecs(hours * 3600);
        return QVariantMap{{"hour", at.time().hour()},
                           {"minute", at.time().minute()},
                           {"days", days}, {"enabled", enabled}};
    };
    s_alarmRecords = {
        alarmAt(11, QString(), true),
        alarmAt(3, QStringLiteral("mtwTfsS"), true),
        alarmAt(5, QString(), false),
        alarmAt(7, QString(), true),
    };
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
    stored.setValue(QStringList{
        "sun", "calendar", "weather", "vo2max", "training-status",
        "training-effect", "endurance", "workouts", "steps", "heart-rate",
        "sleep", "calories", "readiness", "app:asteroid-alarmclock.desktop"});
    const auto restore = qScopeGuard([&] {
        stored.setValue(defaults);
        s_launcherRecords.clear();
        s_agendaRecords.clear();
        s_alarmRecords.clear();
        s_launchedApps.clear();
    });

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
            property int currentVerticalPos: 1
            property int currentHorizontalPos: 0
            property var settingsRequests: []
            function moveTo(x, y) {}
            function changeAllowedDirections() {}
            function restoreDesktop() { Desktop.showSettingsPage = null }
            Component.onCompleted: {
                Desktop.showSettingsPage = function(key) {
                    settingsRequests = settingsRequests.concat([key])
                }
            }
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
    const auto restoreDesktop = qScopeGuard([&] {
        QMetaObject::invokeMethod(host.get(), "restoreDesktop");
    });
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
        // A card outside the 360 px panel is scrolled to its middle first,
        // as a swipe would.
        const qreal offCentre =
            card->mapToScene(card->boundingRect().center()).y()
            - m_window->height() / 2;
        if (qAbs(offCentre) > m_window->height() / 2 - 40) {
            glanceList->setProperty(
                "contentY",
                glanceList->property("contentY").toReal() + offCentre);
            QTest::qWait(50);
        }
        QTest::mouseClick(
            m_window, Qt::LeftButton, Qt::NoModifier,
            card->mapToScene(card->boundingRect().center()).toPoint());
    };

    tap(QStringLiteral("calendar"));
    QTRY_COMPARE(
        s_launchedApps,
        QStringList{"/usr/share/applications/bolide-calendar.desktop"});
    // Weather opens its own detail screen, not the Weather app.
    tap(QStringLiteral("weather"));
    QTRY_COMPARE(host->property("settingsRequests").toStringList(),
                 QStringList{"weather-detail"});
    QCOMPARE(
        s_launchedApps,
        QStringList{"/usr/share/applications/bolide-calendar.desktop"});
    // So does the sun glance.
    tap(QStringLiteral("sun"));
    QTRY_COMPARE(host->property("settingsRequests").toStringList(),
                 (QStringList{"weather-detail", "sun-detail"}));
    // And the VO2 Max row opens its pages, with or without a record.
    tap(QStringLiteral("vo2max"));
    QTRY_COMPARE(host->property("settingsRequests").toStringList(),
                 (QStringList{"weather-detail", "sun-detail", "vo2-detail"}));
    // Training Status, Training Effect and Endurance open their details too.
    tap(QStringLiteral("training-status"));
    tap(QStringLiteral("training-effect"));
    tap(QStringLiteral("endurance"));
    // Last Activity opens its own screen rather than the workout list.
    tap(QStringLiteral("workouts"));
    tap(QStringLiteral("steps"));
    tap(QStringLiteral("heart-rate"));
    tap(QStringLiteral("sleep"));
    tap(QStringLiteral("calories"));
    // Readiness opens its own number screen, not the Fitness readiness page.
    tap(QStringLiteral("readiness"));
    QTRY_COMPARE(host->property("settingsRequests").toStringList(),
                 (QStringList{"weather-detail", "sun-detail", "vo2-detail",
                              "training-detail", "training-effect-detail",
                              "endurance-detail", "last-activity-detail",
                              "steps-detail", "heart-rate-detail",
                              "sleep-detail", "calories-detail",
                              "readiness-detail"}));
    QCOMPARE(
        s_launchedApps,
        QStringList{"/usr/share/applications/bolide-calendar.desktop"});

    // The Alarm glance lists the times that are set, soonest first, and its
    // tap launches the Alarm app (the same desktop file as before).
    const QString alarmId = QStringLiteral("app:asteroid-alarmclock.desktop");
    const auto alarmCard = [&]() {
        auto *loaderItem = cardWithId(alarmId);
        auto *card = loaderItem
            ? loaderItem->property("item").value<QObject *>() : nullptr;
        return card ? card->property("glance").toMap() : QVariantMap();
    };
    const auto timeText = [&](int hours) {
        return now.addSecs(hours * 3600).toString(QStringLiteral("HH:mm"));
    };
    const QString first = QStringLiteral("%1  %2  %3")
        .arg(timeText(3), timeText(7), timeText(11));
    QTRY_COMPARE(alarmCard().value("textLeft").toString(), first);
    QCOMPARE(alarmCard().value("textRight").toString(),
             now.addSecs(3 * 3600).date() == now.date()
                 ? QStringLiteral("Today") : QStringLiteral("Tomorrow"));
    QCOMPARE(alarmCard().value("noData").toBool(), false);

    // Switching an alarm off in the Alarm app updates the glance by the
    // model's own signal; no timer is involved.
    auto *alarms = MockAlarmsModel::instance();
    QVERIFY(alarms);
    alarms->setEnabled(1, false);
    QTRY_COMPARE(alarmCard().value("textLeft").toString(),
                 QStringLiteral("%1  %2").arg(timeText(7), timeText(11)));
    alarms->setEnabled(0, false);
    alarms->setEnabled(3, false);
    QTRY_COMPARE(alarmCard().value("textLeft").toString(),
                 QStringLiteral("No alarms"));
    QCOMPARE(alarmCard().value("noData").toBool(), true);

    s_launchedApps.clear();
    tap(alarmId);
    QTRY_COMPARE(
        s_launchedApps,
        QStringList{"/usr/share/applications/asteroid-alarmclock.desktop"});
    // The alarm tap launched an app; it asked for no settings page.
    QCOMPARE(host->property("settingsRequests").toStringList().size(), 12);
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
    window.setColor(Qt::black);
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

    // The + beside "Today" opens the Calendar's new-event form, with nothing on
    // and above a long list. It is no part of the list: a scroll takes it away.
    QList<QVariantMap> busy;
    for (int i = 0; i < 12; ++i) {
        busy << QVariantMap{{"displayLabel", QStringLiteral("Event %1").arg(i)},
                            {"uniqueId", QStringLiteral("evt-%1").arg(i)},
                            {"startTime", now}, {"endTime", now.addSecs(1800)}};
    }
    for (const auto &events : {QList<QVariantMap>{}, busy}) {
        today.reset();
        request.setValue(QString());
        s_launchedApps.clear();
        today = open(events);
        QVERIFY(today);
        auto *add = named(today.get(), "todayAddEvent").value(0);
        QVERIFY(add);
        QTest::qWait(50);
        const QRectF where = add->mapRectToScene(add->boundingRect());
        QVERIFY(QRectF(0, 0, 320, 360).contains(where));
        QVERIFY(where.width() >= 72);
        auto *title = named(today.get(), "todayLabel").value(0);
        QVERIFY(title);
        const QRectF line = title->mapRectToScene(title->boundingRect());
        QVERIFY(where.top() < line.center().y());
        QVERIFY(where.bottom() > line.center().y());
        QVERIFY(where.left() >= line.right() - 1);
        QVERIFY(where.left() < line.right() + 10);
        saveShot(window, events.isEmpty() ? "today-empty" : "today-busy");
        click(add, add->boundingRect().center());
        QTRY_COMPARE(s_launchedApps, QStringList{calendarFile});
        const QJsonObject asked = QJsonDocument::fromJson(
            request.value().toString().toUtf8()).object();
        QCOMPARE(asked.value("action").toString(), QStringLiteral("add"));
        QCOMPARE(asked.value("date").toString(),
                 QDate::currentDate().toString(Qt::ISODate));
        QVERIFY(!asked.contains("uid"));
        if (!events.isEmpty()) {
            today->setProperty(
                "contentY",
                today->property("contentY").toReal() + where.bottom());
            QVERIFY(add->mapRectToScene(add->boundingRect()).bottom() <= 0);
        }
    }
}

void TestAdaptiveUi::todayWeatherShowsWholeDegreesOnlyWhenSynced()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    s_launcherRecords.clear();
    s_agendaRecords.clear();

    QQmlComponent locale(m_engine);
    locale.setData(
        "import QtQuick 2.9\nQtObject { property int changesObserver: 0 }",
        QUrl());
    const std::unique_ptr<QObject> localeManager(locale.create());
    QVERIFY(localeManager);
    m_engine->rootContext()->setContextProperty(
        QStringLiteral("localeManager"), localeManager.get());

    const auto key = [](const char *name) {
        return QStringLiteral("/org/asteroidos/weather/") + name;
    };
    MockConfigurationValue day0;
    day0.setKey(key("timestamp-day0"));
    MockConfigurationValue id;
    id.setKey(key("day2/id"));
    MockConfigurationValue low;
    low.setKey(key("day2/min-temp"));
    MockConfigurationValue high;
    high.setKey(key("day2/max-temp"));
    MockConfigurationValue fahrenheit;
    fahrenheit.setKey(QStringLiteral("/org/bolideos/settings/use-fahrenheit"));
    const auto restore = qScopeGuard([&] {
        m_engine->rootContext()->setContextProperty(
            QStringLiteral("localeManager"), static_cast<QObject *>(nullptr));
        day0.setValue(0);
        id.setValue(QString());
        low.setValue(0);
        high.setValue(0);
        fahrenheit.setValue(false);
    });

    // Never synced: no timestamp, so the header draws no icon or numbers.
    QQuickWindow window;
    window.resize(320, 360);
    QQmlComponent component(
        m_engine, QUrl(QStringLiteral("qrc:/qml/Today.qml")));
    std::unique_ptr<QQuickItem> today(
        qobject_cast<QQuickItem *>(component.create()));
    QVERIFY2(today, qPrintable(component.errorString()));
    today->setParentItem(window.contentItem());
    today->setWidth(320);
    today->setHeight(360);
    window.show();
    QVERIFY(QTest::qWaitForWindowExposed(&window));
    const auto find = [&](const char *name) -> QQuickItem * {
        QList<QQuickItem *> found;
        collectNamedItems(today.get(), QString::fromLatin1(name), &found);
        return found.value(0);
    };
    QTRY_VERIFY(find("todayHeader"));
    QTRY_VERIFY(find("todayWeatherTemps"));
    QVERIFY(!find("todayWeatherTemps")->isVisible());
    QVERIFY(!find("todayWeatherIcon")->isVisible());

    // A synced day whose temperature keys are missing is not drawn as 0 C.
    day0.setValue(QDateTime::currentSecsSinceEpoch() - 2 * 86400);
    id.setValue(600);
    QTest::qWait(50);
    QVERIFY(!find("todayWeatherTemps")->isVisible());
    QCOMPARE(find("todayWeatherTemps")->property("text").toString().trimmed(),
             QString());

    // Day 2 of a forecast synced two days ago: fractional Kelvin becomes
    // whole degrees, not 8.149999999999977.
    low.setValue(281.15);
    high.setValue(290.15);
    QTRY_VERIFY(find("todayWeatherTemps")->isVisible());
    QCOMPARE(find("todayWeatherTemps")->property("text").toString(),
             QStringLiteral("8\u00B0C\n17\u00B0C"));
    QVERIFY(find("todayWeatherIcon")->isVisible());
    QCOMPARE(find("todayWeatherIcon")->property("name").toString(),
             QStringLiteral("ios-snow-outline"));

    fahrenheit.setValue(true);
    QTRY_COMPARE(find("todayWeatherTemps")->property("text").toString(),
                 QStringLiteral("47\u00B0F\n63\u00B0F"));

    // A day with no weather code or an unusable temperature is not drawn.
    id.setValue(QString());
    QTRY_VERIFY(!find("todayWeatherTemps")->isVisible());
    QVERIFY(!find("todayWeatherIcon")->isVisible());
    id.setValue(600);
    QTRY_VERIFY(find("todayWeatherTemps")->isVisible());
    low.setValue(QStringLiteral("n/a"));
    QTRY_VERIFY(!find("todayWeatherTemps")->isVisible());
    low.setValue(0);
    QTRY_VERIFY(!find("todayWeatherTemps")->isVisible());
    low.setValue(281.15);
    day0.setValue(QDateTime::currentSecsSinceEpoch() - 9 * 86400);
    QTRY_VERIFY(!find("todayWeatherTemps")->isVisible());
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
        "bluetooth", "phonesync", "display", "sound", "nightstand", "units",
        "calendar", "glances", "wallpaper", "watchface", "launcher", "usb",
        "power", "powermanager", "health", "about", "theme",
        "swipepages", "buttons", "workoutpower"
    };
    QStringList failures;
    servePowerd();
    const auto reset = qScopeGuard([] { s_powerdReplies.clear(); });
    const auto check = [&](const QString &where) {
        collectOverflowingText(scene, scene, where, &failures);
        if (shotDir.isEmpty())
            return;
        m_settingsWindow->grabWindow();
        QTest::qWait(150);
        const QString file = shotDir + QLatin1Char('/')
            + QString(where).replace(QLatin1Char('/'), QLatin1Char('-'))
            + QStringLiteral(".png");
        if (!m_settingsWindow->grabWindow().save(file))
            qWarning("could not save %s", qPrintable(file));
    };
    // The rest of a scrolling power page.
    const auto checkScrolled = [&](const QString &where) {
        for (const char *name : {"batteryManagerScroll", "powerManagementFlickable",
                                 "workoutPowerFlickable", "workoutChoiceFlickable",
                                 "phoneSyncFlickable", "phonePairFlickable",
                                 "buttonsFlickable"}) {
            QList<QQuickItem *> found;
            collectNamedItems(scene, QLatin1String(name), &found);
            for (QQuickItem *scroll : found) {
                if (!scroll->isVisible())
                    continue;
                const qreal step = scroll->height() * 0.8;
                const qreal end = scroll->property("contentHeight").toReal()
                    - scroll->height();
                for (int page = 1; (page - 1) * step < end; ++page) {
                    scroll->setProperty("contentY", qMin(page * step, end));
                    check(where + QStringLiteral("-%1").arg(page));
                }
                scroll->setProperty("contentY", 0);
            }
        }
    };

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
                check(where);
            if (route == QStringLiteral("powermanager"))
                checkScrolled(where);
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

        // name, page key, properties, row tapped on that page
        const QList<std::tuple<QString, QString, QVariantMap, QString>> views = {
            {"full-mode", "powermanager", {{"view", "modes"}}, ""},
            {"band", "powermanagement", {{"highlightSection", "sleep"}}, ""},
            {"radios", "syncschedule", {}, ""},
            {"connections", "connections", {}, ""},
            {"phone-sync", "phonesync", {}, ""},
            {"phone-sync-edit", "phonesync", {}, "phoneSyncHowOften"},
            {"phone-pair", "phonesync", {}, "phonePairAnother"},
            {"workouts", "workoutpower", {}, ""},
            {"workout-choice", "workoutpower", {}, "workoutRow_outdoor_run"},
        };
        for (const auto &[name, key, properties, tap] : views) {
            QVERIFY(QMetaObject::invokeMethod(
                m_settingsRoot, "openPageWithProperties",
                Q_ARG(QVariant, key), Q_ARG(QVariant, QVariant(properties))));
            QTest::qWait(120);
            if (!tap.isEmpty()) {
                auto *row = findVisualItem(scene, tap);
                QVERIFY2(row, qPrintable(tap));
                QVERIFY(QMetaObject::invokeMethod(row, "clicked"));
                QTest::qWait(400);
            }
            if (name == QLatin1String("connections")) {
                QStringList texts;
                for (QQuickItem *text : textItems(scene))
                    texts << text->property("text").toString();
                QVERIFY(texts.contains(
                    QStringLiteral("Paused: airplane mode")));
            }
            check(size + QLatin1Char('/') + name);
            checkScrolled(size + QLatin1Char('/') + name);
            QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
            QTest::qWait(120);
        }
    }
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    QVERIFY2(failures.isEmpty(), qPrintable(failures.join('\n')));
}

void TestAdaptiveUi::batteryHistoryScrollsBelowTheProfile()
{
    for (const QString &size : {QStringLiteral("standard"), QStringLiteral("extra-large")}) {
        applyScale(size, size, QStringLiteral("DejaVu Sans"));
        QVERIFY(QMetaObject::invokeMethod(
            m_settingsRoot, "openPageWithProperties",
            Q_ARG(QVariant, QStringLiteral("powermanager")),
            Q_ARG(QVariant, QVariant(QVariantMap{{"view", "health"}}))));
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

void TestAdaptiveUi::batteryHubRowsOpenTheirPages()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    servePowerd();
    const auto reset = qScopeGuard([] { s_powerdReplies.clear(); });

    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "openPage",
                                      Q_ARG(QVariant, QStringLiteral("powermanager"))));
    QQuickItem *hub = nullptr;
    QTRY_VERIFY((hub = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("batteryHubView"))));
    QStringList titles;
    for (QQuickItem *child : hub->childItems()) {
        if (child->objectName().startsWith(QLatin1String("batteryHub"))
                && child->isVisible()
                && child->property("title").isValid())
            titles << child->property("title").toString();
    }
    QCOMPARE(titles, QStringList({"Full mode", "BAND mode", "Workouts",
                                  "Charge limit", "Health & history"}));
    const auto subtitle = [&](const char *name) {
        auto *row = hub->findChild<QQuickItem *>(QLatin1String(name));
        return row ? row->property("subtitle").toString() : QString();
    };
    QCOMPARE(subtitle("batteryHubModes"), QStringLiteral("Normal"));
    QCOMPARE(subtitle("batteryHubLowPower"),
             QStringLiteral("On 23:00-07:00, steps + heart rate"));
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!m_settingsRoot->findChild<QQuickItem *>(QStringLiteral("batteryManagerScroll")));

    // row, the page it opens, the battery view it is on
    const QList<std::tuple<QString, QString, QString>> rows = {
        {"batteryHubModes", "batteryModesView", ""},
        {"batteryHubLowPower", "sleepSectionGroup", ""},
        {"batteryHubWorkouts", "workoutPowerPage", ""},
        {"batteryHubHealth", "batteryHealthView", ""},
        {"batteryHubScreen", "screenSectionGroup", "modes"},
        {"batteryHubRadios", "radiosSectionGroup", "modes"},
    };
    for (const auto &[name, target, view] : rows) {
        QVERIFY(QMetaObject::invokeMethod(
            m_settingsRoot, "openPageWithProperties",
            Q_ARG(QVariant, QStringLiteral("powermanager")),
            Q_ARG(QVariant, QVariant(QVariantMap{{"view", view}}))));
        QQuickItem *link = nullptr;
        QTRY_VERIFY((link = m_settingsRoot->findChild<QQuickItem *>(name)));
        QTest::qWait(400);
        QVERIFY2(link->isVisible(), qPrintable(name));
        QVERIFY(QMetaObject::invokeMethod(link, "clicked"));
        QTRY_VERIFY2(([&, page = target] {
            const auto items = m_settingsRoot->findChildren<QQuickItem *>(page);
            return std::any_of(items.begin(), items.end(),
                               [](QQuickItem *item) { return item->isVisible(); });
        }()), qPrintable(target));
        QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
        QTRY_VERIFY(!m_settingsRoot->findChild<QQuickItem *>(QStringLiteral("batteryManagerScroll")));
    }
}

void TestAdaptiveUi::bluetoothPageUsesAHeartRateStrap()
{
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    const auto strap = [](const char *json) {
        s_powerdReplies.insert(QStringLiteral("GetHeartRateStrap"),
                               QJSValue(QString::fromUtf8(json)));
    };
    const auto reset = qScopeGuard([] {
        s_powerdReplies.clear();
        MockBluetoothModel::s_rows.clear();
    });
    const QString address = QStringLiteral("AA:BB:CC:DD:EE:01");
    MockBluetoothModel::s_rows = {
        {"Speaker", "AA:BB:CC:DD:EE:02", true, false, "paired", false},
        {"HRM 600", address, false, false, "available", true},
    };
    strap("{}");
    QVERIFY(QMetaObject::invokeMethod(
        m_settingsRoot, "openPageWithProperties",
        Q_ARG(QVariant, QStringLiteral("bluetooth")),
        Q_ARG(QVariant, QVariant(QVariantMap()))));
    QQuickItem *saved = nullptr;
    QTRY_VERIFY((saved = m_settingsRoot->findChild<QQuickItem *>(
                     QStringLiteral("heartRateStrapRow"))));
    QTest::qWait(400);
    QVERIFY(!saved->isVisible());
    auto *list = saved->parentItem()->parentItem()->parentItem();
    QCOMPARE(list->property("count").toInt(), 2);
    const auto device = [list](int row) {
        QQuickItem *item = nullptr;
        QMetaObject::invokeMethod(list, "itemAtIndex",
                                  Q_RETURN_ARG(QQuickItem *, item),
                                  Q_ARG(int, row));
        return item;
    };
    QVERIFY(device(0) && device(1));
    QCOMPARE(device(1)->property("subtitle").toString(),
             QStringLiteral("Heart rate strap. Tap to use."));
    QVERIFY(device(1)->height() > 40);

    // Tapping the strap in the list hands it to powerd, and powerd's answer
    // moves it to its own row.
    s_powerdReplies.insert(QStringLiteral("SetHeartRateStrap"), QJSValue(true));
    s_powerdCalls.clear();
    list->setProperty("contentY", device(1)->y() - 40);
    QTest::mouseClick(m_settingsWindow, Qt::LeftButton, Qt::NoModifier,
                      device(1)->mapToScene(
                          device(1)->boundingRect().center()).toPoint());
    const auto argument = [](const char *method, int index) {
        for (const auto &call : qAsConst(s_powerdCalls)) {
            if (call.first == QLatin1String(method))
                return call.second.value(index).toMap().value("value").toString();
        }
        return QStringLiteral("not called");
    };
    QTRY_COMPARE(argument("SetHeartRateStrap", 0), address);
    QCOMPARE(argument("SetHeartRateStrap", 1), QStringLiteral("HRM 600"));

    const auto announce = [&](const char *json) {
        strap(json);
        for (auto *bus : m_settingsRoot->findChildren<MockDBusInterface *>()) {
            if (bus->methods().contains(QStringLiteral("GetHeartRateStrap")))
                QMetaObject::invokeMethod(bus, "heartRateStrapChanged");
        }
    };
    const auto text = [saved] { return saved->property("subtitle").toString(); };
    announce(R"({"address":"AA:BB:CC:DD:EE:01","name":"HRM 600",)"
             R"("state":"searching","bpm":0,"last_check":""})");
    QVERIFY(saved->isVisible());
    QCOMPARE(saved->property("title").toString(), QStringLiteral("HRM 600"));
    QCOMPARE(text(), QStringLiteral("Looking for the strap. Put it on."));
    QVERIFY(!device(1)->isVisible());
    QCOMPARE(device(1)->height(), 0.0);
    QVERIFY(device(0)->isVisible());

    announce(R"({"address":"AA:BB:CC:DD:EE:01","name":"HRM 600",)"
             R"("state":"connected","bpm":72,"last_check":"ok"})");
    QCOMPARE(text(), QStringLiteral("72 bpm"));
    announce(R"({"address":"AA:BB:CC:DD:EE:01","name":"HRM 600",)"
             R"("state":"idle","bpm":0,"last_check":"failed"})");
    QCOMPARE(text(),
             QStringLiteral("Not found. Put it on and tap to try again."));
    // Not checked since the watch started.
    announce(R"({"address":"AA:BB:CC:DD:EE:01","name":"HRM 600",)"
             R"("state":"idle","bpm":0,"last_check":""})");
    QCOMPARE(text(), QStringLiteral("Used in workouts. Tap to check."));

    s_powerdCalls.clear();
    QVERIFY(QMetaObject::invokeMethod(saved, "clicked"));
    QCOMPARE(argument("CheckHeartRateStrap", 0), QString());
    auto *forget = m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("forgetHeartRateStrap"));
    QVERIFY(forget && forget->isVisible());
    QVERIFY(QMetaObject::invokeMethod(forget, "clicked"));
    QCOMPARE(argument("SetHeartRateStrap", 0), QString());
    announce("{}");
    QVERIFY(!saved->isVisible());
    QVERIFY(!forget->isVisible());
    QVERIFY(device(1)->isVisible());
    QVERIFY(QMetaObject::invokeMethod(m_settingsRoot, "backToMainMenu"));
    QTRY_VERIFY(!m_settingsRoot->findChild<QQuickItem *>(
        QStringLiteral("heartRateStrapRow")));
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
    QTest::newRow("three-second-touch") << true << 0 << 3000;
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
    QCOMPARE(grid->property("pressAndHoldInterval").toInt(), 3000);
    grid->setProperty("pressAndHoldInterval", interval);
    grid->setParentItem(m_window->contentItem());
    grid->setZ(10);
    grid->setPosition(QPointF(20, 20));
    grid->setSize(QSizeF(280, 320));
    QVERIFY(QMetaObject::invokeMethod(grid.get(), "changeAllowedDirections"));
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
        // Moving on with the finger still down must not drag the panels.
        // Qt merges touch moves that arrive within one frame.
        for (int y = 160; y >= 40; y -= 20) {
            sequence.move(0, QPoint(160, y), m_window).commit();
            QTest::qWait(20);
        }
        sequence.release(0, QPoint(160, 40), m_window).commit();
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
    QCOMPARE(grid->property("normalizedVerOffset").toReal(), 0.0);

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

// A Settings panel as the compositor shows it, open on `page`.
static std::unique_ptr<QQuickItem> openSettingsPanel(
    QQmlEngine *engine, QQuickWindow *window, const QString &page)
{
    QQmlComponent component(engine, QUrl(QStringLiteral("qrc:/qml/SettingsPanel.qml")));
    std::unique_ptr<QQuickItem> panel(qobject_cast<QQuickItem *>(component.create()));
    if (!panel)
        return panel;
    panel->setParentItem(window->contentItem());
    panel->setZ(50);
    QMetaObject::invokeMethod(panel.get(), "show");
    if (!page.isEmpty())
        QMetaObject::invokeMethod(panel.get(), "showPage", Q_ARG(QVariant, page));
    return panel;
}

static QObject *currentSettingsPage(QQuickItem *panel)
{
    auto *stack = panel->findChild<QQuickItem *>(QStringLiteral("settingsLayerStack"));
    return stack ? stack->property("currentLayer").value<QObject *>() : nullptr;
}

static QPoint centreOf(QQuickItem *item)
{
    return item->mapToScene(QPointF(item->width() / 2, item->height() / 2)).toPoint();
}

void TestAdaptiveUi::aFacePageFromTheWatchfaceReturnsToIt_data()
{
    QTest::addColumn<bool>("held");
    QTest::newRow("held") << true;
    QTest::newRow("settings-menu") << false;
}

void TestAdaptiveUi::aFacePageFromTheWatchfaceReturnsToIt()
{
    QFETCH(bool, held);
    m_window->resize(320, 360);
    QTemporaryDir assets;
    QVERIFY(QDir(assets.path()).mkdir(QStringLiteral("watchfaces")));
    const QString facePath = assets.filePath(QStringLiteral("watchfaces/020-stride.qml"));
    QVERIFY(QFile::link(QStringLiteral(STRIDE_WATCHFACE_QML), facePath));
    MockConfigurationValue face;
    face.setKey(QStringLiteral("/desktop/bolide/watchface"));
    const QVariant previous = face.value();
    const auto restore = qScopeGuard([&] { face.setValue(previous); });

    const auto panel = openSettingsPanel(m_engine, m_window, QString());
    QVERIFY(panel);
    const auto active = [&] { return panel->property("active").toBool(); };
    const auto open = [&] {
        return held ? QMetaObject::invokeMethod(panel.get(), "showWatchfacePage")
                    : QMetaObject::invokeMethod(panel.get(), "showPage",
                                                Q_ARG(QVariant, QStringLiteral("watchface")));
    };
    QVariant wentBack;

    QVERIFY(open());
    QTRY_VERIFY(currentSettingsPage(panel.get()));
    QTRY_COMPARE(panel->x(), 0.0);
    // Like any Settings page it is still there after a short screen-off.
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "displayTurnedOff", Q_ARG(QVariant, true)));
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "displayTurningOn"));
    QVERIFY(active() && panel->isVisible());

    QVERIFY(QMetaObject::invokeMethod(panel.get(), "goBack", Q_RETURN_ARG(QVariant, wentBack)));
    QVERIFY(wentBack.toBool());
    QTRY_COMPARE(active(), !held);
    QCOMPARE(face.value(), previous);

    QVERIFY(open());
    QTRY_VERIFY(currentSettingsPage(panel.get()));
    QTRY_COMPARE(panel->x(), 0.0);
    auto *page = qobject_cast<QQuickItem *>(currentSettingsPage(panel.get()));
    page->setProperty("assetPath", QUrl::fromLocalFile(assets.path()).toString() + "/");
    auto *grid = page->findChild<QQuickItem *>(QStringLiteral("watchfacePreviewGrid"));
    QTRY_COMPARE(grid->property("count").toInt(), 1);
    QTest::qWait(300);
    QTest::mouseClick(m_window, Qt::LeftButton, Qt::NoModifier, QPoint(80, 60));
    QTRY_COMPARE(face.value().toString(), QUrl::fromLocalFile(facePath).toString());
    QTest::qWait(300);
    QCOMPARE(active(), !held);
}

void TestAdaptiveUi::aSidewaysSwipeGoesBackAndNeverPicks_data()
{
    QTest::addColumn<QString>("page");
    QTest::addColumn<QPoint>("from");
    QTest::addColumn<QPoint>("to");
    QTest::addColumn<bool>("goesBack");
    const QPoint left(70, 200);
    const QPoint right(150, 206);
    QTest::newRow("menu-right") << QString() << left << right << true;
    QTest::newRow("menu-left") << QString() << right << left << false;
    for (const QString &page : {QStringLiteral("wallpaper"), QStringLiteral("watchface"),
                                QStringLiteral("theme"), QStringLiteral("quickpanel"),
                                QStringLiteral("powermanager")}) {
        QTest::newRow(qPrintable(page + QStringLiteral("-right")))
            << page << left << right << true;
        QTest::newRow(qPrintable(page + QStringLiteral("-left")))
            << page << right << left << false;
        QTest::newRow(qPrintable(page + QStringLiteral("-short")))
            << page << left << QPoint(105, 202) << false;
    }
}

void TestAdaptiveUi::aSidewaysSwipeGoesBackAndNeverPicks()
{
    QFETCH(QString, page);
    QFETCH(QPoint, from);
    QFETCH(QPoint, to);
    QFETCH(bool, goesBack);
    m_window->resize(320, 360);
    MockConfigurationValue wallpaper;
    wallpaper.setKey(QStringLiteral("/desktop/bolide/background-filename"));
    MockConfigurationValue face;
    face.setKey(QStringLiteral("/desktop/bolide/watchface"));
    const QVariant previousWallpaper = wallpaper.value();
    const QVariant previousFace = face.value();

    const auto panel = openSettingsPanel(m_engine, m_window, page);
    QVERIFY(panel);
    QTRY_COMPARE(panel->property("x").toReal(), 0.0);
    if (page.isEmpty())
        QTRY_VERIFY(panel->findChild<QQuickItem *>(QStringLiteral("settingsRootList")));
    else
        QTRY_VERIFY(currentSettingsPage(panel.get()));
    QPointer<QObject> opened = currentSettingsPage(panel.get());
    QTest::qWait(300);

    drag(m_window, from, to, QTest::createTouchDevice());
    QTest::qWait(300);
    QCOMPARE(wallpaper.value(), previousWallpaper);
    QCOMPARE(face.value(), previousFace);
    if (page.isEmpty()) {
        QVERIFY(!currentSettingsPage(panel.get()));
        QTRY_COMPARE(panel->property("active").toBool(), !goesBack);
    } else {
        QTRY_COMPARE(currentSettingsPage(panel.get()),
                     goesBack ? nullptr : opened.data());
        QVERIFY(panel->property("active").toBool());
    }
}

void TestAdaptiveUi::wallpaperPickerOpensAtTheCurrentPicture()
{
    m_window->resize(320, 360);
    const QString assets = QUrl::fromLocalFile(
        QDir(QStringLiteral(SHELL_WALLPAPERS_DIR)).absolutePath() + QLatin1Char('/')).toString();
    MockConfigurationValue wallpaper;
    wallpaper.setKey(QStringLiteral("/desktop/bolide/background-filename"));
    const QVariant previous = wallpaper.value();
    const auto restore = qScopeGuard([&] { wallpaper.setValue(previous); });
    wallpaper.setValue(QString(assets + QStringLiteral("full/012-lotus-tide.jpg")));

    QQmlComponent component(
        m_engine, QUrl(QStringLiteral("qrc:/qml/settings/WallpaperPage.qml")));
    const std::unique_ptr<QQuickItem> picker(qobject_cast<QQuickItem *>(
        component.createWithInitialProperties({{"assetPath", assets}})));
    QVERIFY2(picker, qPrintable(component.errorString()));
    picker->setParentItem(m_window->contentItem());
    picker->setSize(QSizeF(320, 360));
    picker->setZ(40);

    const auto centre = [&] {
        auto *tile = findVisualItem(
            picker.get(), QStringLiteral("wallpaperChoice-012-lotus-tide"));
        return tile ? tile->mapToScene(QPointF(0, tile->height() / 2)).y() : -1.0;
    };
    QTRY_VERIFY(qAbs(centre() - 180) < 2);
}

void TestAdaptiveUi::wallpaperChangesOnlyAfterSet()
{
    m_window->resize(320, 360);
    MockConfigurationValue wallpaper;
    wallpaper.setKey(QStringLiteral("/desktop/bolide/background-filename"));
    const QVariant previous = wallpaper.value();
    const auto restore = qScopeGuard([&] { wallpaper.setValue(previous); });
    wallpaper.setValue(QStringLiteral("solid:#331933"));

    const auto panel = openSettingsPanel(m_engine, m_window, QStringLiteral("wallpaper"));
    QVERIFY(panel);
    QTRY_COMPARE(panel->property("x").toReal(), 0.0);
    QTRY_VERIFY(currentSettingsPage(panel.get()));
    QPointer<QObject> picker = currentSettingsPage(panel.get());
    auto *touch = QTest::createTouchDevice();
    const auto openPreview = [&] {
        auto *tile = namedItem(panel.get(), QStringLiteral("solidWallpaper-#10284A"));
        if (!tile)
            return false;
        const QPoint navy = tile->mapToScene(QPointF(tile->width() / 2, 20)).toPoint();
        QTest::touchEvent(m_window, touch).press(0, navy, m_window);
        QTest::touchEvent(m_window, touch).release(0, navy, m_window);
        return QTest::qWaitFor([&] {
            auto *page = currentSettingsPage(panel.get());
            return page && page->objectName() == QLatin1String("wallpaperPreview");
        }, 2000);
    };
    const auto tap = [&](const char *name) {
        auto *preview = qobject_cast<QQuickItem *>(currentSettingsPage(panel.get()));
        const QPoint point = centreOf(preview->findChild<QQuickItem *>(QLatin1String(name)));
        QTest::touchEvent(m_window, touch).press(0, point, m_window);
        QTest::touchEvent(m_window, touch).release(0, point, m_window);
    };

    QVERIFY(openPreview());
    QCOMPARE(wallpaper.value().toString(), QStringLiteral("solid:#331933"));
    tap("wallpaperPreviewCancel");
    QTRY_COMPARE(currentSettingsPage(panel.get()), picker.data());

    QVERIFY(openPreview());
    drag(m_window, QPoint(70, 150), QPoint(200, 150), touch);
    QTRY_COMPARE(currentSettingsPage(panel.get()), picker.data());
    QCOMPARE(wallpaper.value().toString(), QStringLiteral("solid:#331933"));

    QVERIFY(openPreview());
    tap("wallpaperPreviewSet");
    QTRY_VERIFY(!currentSettingsPage(panel.get()));
    QCOMPARE(wallpaper.value().toString(), QStringLiteral("solid:#10284A"));
    QVERIFY(panel->property("active").toBool());
}

void TestAdaptiveUi::aHeldWallpaperIsDeletedOnlyAfterDelete()
{
    m_window->resize(320, 360);
    QTemporaryDir directory;
    const QDir folder(directory.path());
    const QDir shipped(QStringLiteral(SHELL_WALLPAPERS_DIR "/full"));
    for (const QString &size : {QStringLiteral("full"), QStringLiteral("160")}) {
        folder.mkdir(size);
        for (const QString &name : shipped.entryList({"*.jpg", "*.qml"}, QDir::Files))
            QVERIFY(QFile::copy(shipped.filePath(name), folder.filePath(size + '/' + name)));
    }
    const QString assets = QUrl::fromLocalFile(directory.path() + '/').toString();
    MockConfigurationValue wallpaper;
    wallpaper.setKey(QStringLiteral("/desktop/bolide/background-filename"));
    const QVariant previous = wallpaper.value();
    const auto restore = qScopeGuard([&] { wallpaper.setValue(previous); });
    const QString lotus = assets + QStringLiteral("full/012-lotus-tide.jpg");
    wallpaper.setValue(lotus);

    const auto panel = openSettingsPanel(m_engine, m_window, QStringLiteral("wallpaper"));
    QVERIFY(panel);
    QTRY_COMPARE(panel->property("x").toReal(), 0.0);
    QTRY_VERIFY(currentSettingsPage(panel.get()));
    QPointer<QObject> picker = currentSettingsPage(panel.get());
    picker->setProperty("assetPath", assets);
    auto *grid = picker->findChild<QQuickItem *>(QStringLiteral("wallpaperGrid"));
    QVERIFY(grid);
    auto *touch = QTest::createTouchDevice();
    const auto tile = [&](const char *name) {
        return findVisualItem(grid, QLatin1String("wallpaperChoice-") + QLatin1String(name));
    };
    const auto hold = [&](const char *name) {
        // The picture is off the screen until the picker has moved to it.
        if (!QTest::qWaitFor([&] {
                return tile(name) && centreOf(tile(name)).y() > 0
                    && centreOf(tile(name)).y() < 360;
            }, 5000))
            return false;
        const QPoint point = centreOf(tile(name));
        QTest::touchEvent(m_window, touch).press(0, point, m_window);
        const bool asked = QTest::qWaitFor([&] {
            auto *page = currentSettingsPage(panel.get());
            return page && page->property("deleting").toBool();
        }, 3000);
        QTest::touchEvent(m_window, touch).release(0, point, m_window);
        QTest::qWait(100);
        return asked && currentSettingsPage(panel.get())->property("deleting").toBool();
    };
    const auto tap = [&](const char *name) {
        auto *question = qobject_cast<QQuickItem *>(currentSettingsPage(panel.get()));
        const QPoint point = centreOf(question->findChild<QQuickItem *>(QLatin1String(name)));
        QTest::touchEvent(m_window, touch).press(0, point, m_window);
        QTest::touchEvent(m_window, touch).release(0, point, m_window);
    };
    const auto files = [&](const char *name) {
        int count = 0;
        for (const char *size : {"full/", "160/"})
            for (const char *suffix : {".jpg", ".qml"})
                count += folder.exists(QLatin1String(size) + QLatin1String(name)
                                       + QLatin1String(suffix));
        return count;
    };

    QVERIFY(hold("013-azure-serpent"));
    tap("wallpaperPreviewCancel");
    QTRY_COMPARE(currentSettingsPage(panel.get()), picker.data());
    QCOMPARE(files("013-azure-serpent"), 2);

    // A picture that isn't in use: the wallpaper and the place stay.
    const qreal position = grid->property("contentY").toReal()
        - grid->property("originY").toReal();
    QVERIFY(hold("013-azure-serpent"));
    tap("wallpaperPreviewDelete");
    QTRY_COMPARE(currentSettingsPage(panel.get()), picker.data());
    QTRY_VERIFY(!tile("013-azure-serpent"));
    QCOMPARE(files("013-azure-serpent"), 0);
    QCOMPARE(files("012-lotus-tide"), 2);
    QCOMPARE(wallpaper.value().toString(), lotus);
    QTest::qWait(100);
    QCOMPARE(grid->property("contentY").toReal() - grid->property("originY").toReal(), position);

    // The one in use gives way to the standard picture, and that one to black.
    QVERIFY(hold("012-lotus-tide"));
    tap("wallpaperPreviewDelete");
    const QString standard = assets + QStringLiteral("full/000-flatmesh.jpg");
    QTRY_COMPARE(wallpaper.value().toString(), standard);
    QTRY_VERIFY(!tile("012-lotus-tide"));
    QTest::qWait(100);
    grid->setProperty("contentY", grid->property("originY"));
    QCOMPARE(files("000-flatmesh"), 4);
    QVERIFY(hold("000-flatmesh"));
    tap("wallpaperPreviewDelete");
    QTRY_COMPARE(wallpaper.value().toString(), QStringLiteral("solid:#000000"));
    QCOMPARE(files("000-flatmesh"), 0);

    // Only files of the folder itself can be named.
    WallpaperStore store;
    QFile outside(folder.filePath("011-star-gate.jpg"));
    QVERIFY(outside.open(QIODevice::WriteOnly));
    QVERIFY(!store.remove(QUrl(assets), QStringLiteral("../011-star-gate.jpg")));
    QVERIFY(!store.remove(QUrl(assets), QString()));
    QVERIFY(outside.exists());
    QCOMPARE(files("011-star-gate"), 2);
}

void TestAdaptiveUi::aHeldDragHandleDoesNotGoBack()
{
    // The handle holds its touch from the press, so the swipe never takes it.
    m_window->resize(320, 360);
    const auto panel = openSettingsPanel(m_engine, m_window, QStringLiteral("glances"));
    QVERIFY(panel);
    QTRY_COMPARE(panel->property("x").toReal(), 0.0);
    QTRY_VERIFY(currentSettingsPage(panel.get()));
    QPointer<QObject> page = currentSettingsPage(panel.get());
    QQuickItem *handle = nullptr;
    QTRY_VERIFY((handle = namedItem(panel.get(), QStringLiteral("glanceDragHandle"))));
    const QPoint from = centreOf(handle);
    drag(m_window, from, from + QPoint(from.x() < 160 ? 120 : 60, 4),
         QTest::createTouchDevice());
    QTest::qWait(300);
    QCOMPARE(currentSettingsPage(panel.get()), page.data());
}

void TestAdaptiveUi::listsStillScrollAndTapByTouch()
{
    m_window->resize(320, 360);
    const auto panel = openSettingsPanel(m_engine, m_window, QStringLiteral("glances"));
    QVERIFY(panel);
    QTRY_COMPARE(panel->property("x").toReal(), 0.0);
    QTRY_VERIFY(currentSettingsPage(panel.get()));
    QPointer<QObject> page = currentSettingsPage(panel.get());
    QQuickItem *handle = nullptr;
    QTRY_VERIFY((handle = namedItem(panel.get(), QStringLiteral("glanceDragHandle"))));
    QQuickItem *list = handle;
    while (list && !list->inherits("QQuickFlickable"))
        list = list->parentItem();
    QVERIFY(list);
    const qreal before = list->property("contentY").toReal();
    auto *touch = QTest::createTouchDevice();

    // Up and slightly to the right, as a thumb does.
    drag(m_window, QPoint(120, 280), QPoint(165, 120), touch);
    QTRY_VERIFY(list->property("contentY").toReal() > before + 60);
    QTRY_VERIFY(!list->property("moving").toBool());
    QCOMPARE(currentSettingsPage(panel.get()), page.data());

    MockConfigurationValue stored;
    stored.setKey(QStringLiteral("/desktop/bolide/glances/list"));
    const QVariant previous = stored.value();
    const auto restore = qScopeGuard([&] { stored.setValue(previous); });
    QQuickItem *remove = nullptr;
    for (QQuickItem *item : namedItems(panel.get(), QStringLiteral("glanceRemove"))) {
        const QPoint at = centreOf(item);
        if (item->isVisible() && at.y() > 100 && at.y() < 300)
            remove = item;
    }
    QVERIFY(remove);
    const QPoint at = centreOf(remove);
    QTest::touchEvent(m_window, touch).press(0, at, m_window);
    QTest::touchEvent(m_window, touch).release(0, at, m_window);
    QTRY_VERIFY(stored.value() != previous);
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
    const QString noStepRows = QStringLiteral(
        "{\"version\":1,\"available\":false,\"day\":\"2026-12-09\","
        "\"steps\":{\"available\":false,\"total\":0,"
        "\"sample_count\":0,\"latest_ts_ms\":0}}");
    QVERIFY(QMetaObject::invokeMethod(face.get(), "refreshSteps"));
    health->replyHealth(QString(noStepRows).replace(
        QStringLiteral("2026-12-09"), QStringLiteral("2026-12-08")));
    QCOMPARE(face->property("todaySteps").toDouble(), -1.0);
    QVERIFY(!face->property("healthFault").toString().isEmpty());
    QVERIFY(QMetaObject::invokeMethod(face.get(), "refreshSteps"));
    health->replyHealth(noStepRows);
    QCOMPARE(face->property("todaySteps").toDouble(), 0.0);
    QVERIFY(face->property("healthFault").toString().isEmpty());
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

void TestAdaptiveUi::bundledWallpapersCanBeSelected_data()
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
                                QStringLiteral("019-spirit-sea"),
                                QStringLiteral("020-neon-dusk"),
                                QStringLiteral("021-graphite-waves"),
                                QStringLiteral("022-aurora")}) {
        QTest::newRow(qPrintable(name + QStringLiteral("-round"))) << name << true;
        QTest::newRow(qPrintable(name + QStringLiteral("-rectangle"))) << name << false;
    }
}

void TestAdaptiveUi::bundledWallpapersCanBeSelected()
{
    QFETCH(QString, filename);
    QFETCH(bool, round);
    const QSize size(320, round ? 320 : 360);
    MockConfigurationValue preference;
    preference.setKey(QStringLiteral("/desktop/bolide/background-filename"));
    const QVariant previous = preference.value();
    preference.setValue(QStringLiteral("solid:#331933"));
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
    // The grid only creates delegates near the viewport, so scroll to the row
    // first; again if the picker moves to its current picture after that.
    QTRY_VERIFY(grid->property("cellHeight").toReal() > 0);
    QTRY_VERIFY(grid->setProperty("contentY",
                                  (index / 2) * grid->property("cellHeight").toReal())
                && (choice = findVisualItem(
                        picker.get(), QStringLiteral("wallpaperChoice-") + filename)));
    grid->setProperty("contentY", choice->y());
    QTest::qWait(50);
    const QPoint click = choice->mapToScene(
        QPointF(choice->width() / 2, choice->height() / 2)).toPoint();
    QVERIFY(QRect(QPoint(), size).contains(click));
    QSignalSpy previewed(picker.get(), SIGNAL(previewRequested(QString)));
    QVERIFY(previewed.isValid());
    QTest::mouseClick(m_window, Qt::LeftButton, Qt::NoModifier, click);
    QTRY_COMPARE(previewed.count(), 1);
    QCOMPARE(QUrl(previewed.first().first().toString()).toLocalFile(), imagePath);
    QCOMPARE(preference.value(), QVariant(QStringLiteral("solid:#331933")));
    QVERIFY(QMetaObject::invokeMethod(picker.get(), "select",
                                     Q_ARG(QVariant, previewed.first().first())));
    QCOMPARE(QUrl(preference.value().toString()).toLocalFile(), imagePath);
}

void TestAdaptiveUi::pureBlackIsTheFirstWallpaperChoice()
{
    MockConfigurationValue preference;
    preference.setKey(QStringLiteral("/desktop/bolide/background-filename"));
    const QVariant previous = preference.value();
    const auto restore = qScopeGuard([&] { preference.setValue(previous); });
    preference.setValue(QStringLiteral("solid:#331933"));
    applyScale(QStringLiteral("standard"), QStringLiteral("standard"));
    const auto panel = openSettingsPanel(m_engine, m_window, QStringLiteral("wallpaper"));
    QVERIFY(panel);
    QTRY_COMPARE(panel->property("x").toReal(), 0.0);
    QQuickItem *choice = nullptr;
    QTRY_VERIFY((choice = findVisualItem(panel.get(), QStringLiteral("pureBlackChoice"))));
    const auto centre = [&] {
        return choice->mapToScene(QPointF(choice->width() / 2, choice->height() / 2)).toPoint();
    };
    QTRY_VERIFY(QRect(0, 0, 320, 360).contains(centre()));
    QTest::qWait(100);
    QTest::mouseClick(m_window, Qt::LeftButton, Qt::NoModifier, centre());
    QQuickItem *set = nullptr;
    QTRY_VERIFY((set = findVisualItem(panel.get(), QStringLiteral("wallpaperPreviewSet"))));
    QTest::qWait(300);
    QTest::mouseClick(m_window, Qt::LeftButton, Qt::NoModifier,
                      set->mapToScene(QPointF(set->width() / 2, set->height() / 2)).toPoint());
    QTRY_COMPARE(preference.value().toString(), QStringLiteral("solid:#000000"));
}

void TestAdaptiveUi::aFaceColorIsSavedAndShown()
{
    MockConfigurationValue first, second, direction;
    first.setKey(QStringLiteral("/desktop/bolide/watchface/foreground-color"));
    second.setKey(QStringLiteral("/desktop/bolide/watchface/foreground-gradient-color"));
    direction.setKey(QStringLiteral("/desktop/bolide/watchface/foreground-gradient-direction"));
    const QVariant previous[] = {first.value(), second.value(), direction.value()};
    const auto restore = qScopeGuard([&] {
        first.setValue(previous[0]);
        second.setValue(previous[1]);
        direction.setValue(previous[2]);
    });
    const auto panel = openSettingsPanel(m_engine, m_window, QStringLiteral("facecolor"));
    QVERIFY(panel);
    QTRY_COMPARE(panel->property("x").toReal(), 0.0);
    QObject *colors = nullptr;
    QTRY_VERIFY((colors = findVisualItem(panel.get(), QStringLiteral("faceColors"))));
    QVERIFY(colors->property("plain").toBool());

    QPointer<QObject> page = currentSettingsPage(panel.get());
    QVERIFY(page);

    const auto tap = [&](const char *name) {
        QQuickItem *item = nullptr;
        QTRY_VERIFY2((item = findVisualItem(panel.get(), QString::fromLatin1(name))), name);
        QTest::qWait(50);
        // Big enough to hit, and all of them fit without scrolling.
        QVERIFY2(item->width() >= 88 && item->height() >= 48, name);
        QVERIFY2(QRectF(0, 0, 320, 360).contains(item->mapRectToScene(
            QRectF(0, 0, item->width(), item->height()))), name);
        QTest::mouseClick(m_window, Qt::LeftButton, Qt::NoModifier, centreOf(item));
    };
    auto *finger = QTest::createTouchDevice();
    // Slides over the field and lets go at `to`; the colour shown last is
    // the one picked.
    const auto pick = [&](const char *button, const QPoint &from, const QPoint &to,
                          QColor *shown) {
        tap(button);
        QTRY_VERIFY(currentSettingsPage(panel.get()) != page);
        auto *picker = qobject_cast<QQuickItem *>(currentSettingsPage(panel.get()));
        QVERIFY(picker);
        QCOMPARE(picker->objectName(), QStringLiteral("colorPicker"));
        auto *band = picker->findChild<QQuickItem *>(QStringLiteral("colorBand"));
        QVERIFY(band);
        QVERIFY(!band->isVisible());
        auto touch = QTest::touchEvent(m_window, finger, false);
        touch.press(0, from, m_window).commit();
        QTRY_VERIFY(band->isVisible());
        for (int step = 1; step <= 8; ++step) {
            touch.move(0, from + (to - from) * (step / 8.0), m_window).commit();
            QTest::qWait(16);
            const qreal y = from.y() + (to.y() - from.y()) * (step / 8.0);
            QVERIFY2(y < band->y() || y > band->y() + band->height(),
                     "the finger covers the colour");
        }
        *shown = band->property("color").value<QColor>();
        touch.release(0, to, m_window).commit();
        QTRY_COMPARE(currentSettingsPage(panel.get()), page.data());
    };

    QColor shown;
    pick("faceColorFirst", QPoint(160, 90), QPoint(160, 340), &shown);
    QTRY_COMPARE(first.value().toString(), shown.name());
    QVERIFY(shown.hsvSaturation() > 200);
    QVERIFY(!colors->property("gradient").toBool());
    const QString single = first.value().toString();

    // Backing out of the picker changes nothing.
    tap("faceColorFirst");
    QTRY_VERIFY(currentSettingsPage(panel.get()) != page);
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "goBack"));
    QTRY_COMPARE(currentSettingsPage(panel.get()), page.data());
    QCOMPARE(first.value().toString(), single);

    const QPoint chosen(80, 150);
    pick("faceColorSecond", QPoint(160, 180), chosen, &shown);
    QTRY_COMPARE(second.value().toString(), shown.name());
    QCOMPARE(first.value().toString(), single);
    QVERIFY(colors->property("gradient").toBool());

    // The ring waits where that colour was picked.
    tap("faceColorSecond");
    QTRY_VERIFY(currentSettingsPage(panel.get()) != page);
    auto *ring = currentSettingsPage(panel.get())->findChild<QQuickItem *>(
        QStringLiteral("colorRing"));
    QVERIFY(ring);
    QTRY_VERIFY2((centreOf(ring) - chosen).manhattanLength() <= 4,
                 qPrintable(QStringLiteral("%1,%2").arg(centreOf(ring).x())
                                .arg(centreOf(ring).y())));
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "goBack"));
    QTRY_COMPARE(currentSettingsPage(panel.get()), page.data());
    for (const char *way : {"nw", "n", "ne", "w", "e", "sw", "s", "se", "radial"}) {
        tap(qPrintable(QStringLiteral("faceGradient-") + QLatin1String(way)));
        QTRY_COMPARE(direction.value().toString(), QString::fromLatin1(way));
    }

    // The middle is plain white, but only a small spot of it.
    pick("faceColorSecond", QPoint(250, 300), QPoint(200, 180), &shown);
    QVERIFY2(shown.hsvSaturation() > 80, qPrintable(shown.name()));
    pick("faceColorSecond", QPoint(250, 300), QPoint(160, 180), &shown);
    QTRY_COMPARE(second.value().toString().toUpper(), QStringLiteral("#FFFFFF"));

    tap("faceColorSingle");
    QTRY_VERIFY(!colors->property("gradient").toBool());
    QCOMPARE(first.value().toString(), single);
}

void TestAdaptiveUi::lowPowerFaceReadsOnlyTodaysStepsWhileAwake()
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
        QStringLiteral(LOWPOWER_WATCHFACE_QML)));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> face(
        qobject_cast<QQuickItem *>(component.create(&context)));
    QVERIFY2(face, qPrintable(component.errorString()));
    face->setSize(QSizeF(320, 360));
    auto *health = face->findChild<MockDBusInterface *>(
        QStringLiteral("lowPowerHealth"));
    QVERIFY(health);
    QCOMPARE(health->service(), QStringLiteral("org.bolideos.powerd"));
    QVERIFY(!health->signalsEnabled());
    QVERIFY(health->methods().isEmpty());
    QCOMPARE(face->property("todaySteps").toDouble(), -1.0);

    auto summary = [](const QString &day, const QJsonValue &total) {
        return QString::fromUtf8(QJsonDocument(QJsonObject{
            {"version", 1}, {"available", true}, {"day", day},
            {"steps", QJsonObject{{"available", true}, {"total", total}}}
        }).toJson(QJsonDocument::Compact));
    };
    const QString valid = summary(QStringLiteral("2026-12-09"), 3457);
    clock.setEnabled(true);
    QCOMPARE(health->methods(), QStringList{QStringLiteral("GetHealthSummary")});
    health->replyHealth(valid);
    QCOMPARE(face->property("todaySteps").toDouble(), 3457.0);
    QVERIFY(face->property("healthFault").toString().isEmpty());

    // A reachable store with no step rows today is a real 0, not an error.
    const QString noStepRows = QStringLiteral(
        "{\"version\":1,\"available\":false,\"day\":\"2026-12-09\","
        "\"steps\":{\"available\":false,\"total\":0,"
        "\"sample_count\":0,\"latest_ts_ms\":0}}");
    clock.setTime(clock.time().addSecs(60));
    health->replyHealth(noStepRows);
    QCOMPARE(face->property("todaySteps").toDouble(), 0.0);
    QVERIFY(face->property("healthFault").toString().isEmpty());

    const QString invalidDay = summary(QStringLiteral("2026-12-08"), 7000);
    clock.setTime(clock.time().addSecs(60));
    health->replyHealth(invalidDay);
    QCOMPARE(face->property("todaySteps").toDouble(), -1.0);
    QVERIFY(!face->property("healthFault").toString().isEmpty());

    // No new health request while ambient or hidden; last cached value stays.
    clock.setTime(clock.time().addSecs(60));
    health->replyHealth(summary(QStringLiteral("2026-12-09"), 5000));
    QCOMPARE(face->property("todaySteps").toDouble(), 5000.0);
    context.setContextProperty(QStringLiteral("displayAmbient"), true);
    const int ambientCalls = health->methods().size();
    clock.setTime(clock.time().addSecs(60));
    QCOMPARE(health->methods().size(), ambientCalls);
    QCOMPARE(face->property("todaySteps").toDouble(), 5000.0);

    context.setContextProperty(QStringLiteral("displayAmbient"), false);
    context.setContextProperty(QStringLiteral("watchfaceVisible"), false);
    const int hiddenCalls = health->methods().size();
    clock.setTime(clock.time().addSecs(60));
    QCOMPARE(health->methods().size(), hiddenCalls);
}

void TestAdaptiveUi::lowPowerFaceShowsHeartRateAndDimsWhenStale()
{
    MockWallClock clock;
    clock.setTime(QDateTime(QDate(2026, 12, 9), QTime(10, 8)));
    QQmlContext context(m_engine->rootContext());
    context.setContextProperty(QStringLiteral("wallClock"), &clock);
    context.setContextProperty(QStringLiteral("watchfacePreview"), false);
    context.setContextProperty(QStringLiteral("watchfaceVisible"), true);
    context.setContextProperty(QStringLiteral("displayAmbient"), false);
    context.setContextProperty(QStringLiteral("powerdDisplay"),
                               QVariantMap{{"batteryKnown", true}, {"batteryLevel", 86},
                                           {"chargingVisualActive", false}});
    QQmlComponent component(m_engine, QUrl::fromLocalFile(
        QStringLiteral(LOWPOWER_WATCHFACE_QML)));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> face(
        qobject_cast<QQuickItem *>(component.create(&context)));
    QVERIFY2(face, qPrintable(component.errorString()));
    face->setSize(QSizeF(320, 360));
    auto *health = face->findChild<MockDBusInterface *>(
        QStringLiteral("lowPowerHealth"));
    QVERIFY(health);

    const qint64 nowMs = clock.time().toMSecsSinceEpoch();
    auto summaryWithHr = [&](qint64 tsMs) {
        return QString::fromUtf8(QJsonDocument(QJsonObject{
            {"version", 1}, {"available", true},
            {"day", QStringLiteral("2026-12-09")},
            {"steps", QJsonObject{{"available", true}, {"total", 3457}}},
            {"heart_rate", QJsonObject{
                 {"available", true}, {"bpm", 89}, {"ts_ms", double(tsMs)}}}
        }).toJson(QJsonDocument::Compact));
    };
    QVERIFY(QMetaObject::invokeMethod(face.get(), "refreshSummary"));
    health->replyHealth(summaryWithHr(nowMs));
    QCOMPARE(face->property("hrBpm").toInt(), 89);
    QVERIFY(!face->property("hrStale").toBool());
    QCOMPARE(face->findChild<QQuickItem *>(QStringLiteral("lowPowerBattery"))
                 ->property("text").toString(), QStringLiteral("86%"));

    // Stale beyond the 10-minute threshold: value stays, but is dimmed.
    clock.setTime(clock.time().addSecs(11 * 60));
    health->replyHealth(summaryWithHr(nowMs));
    QCOMPARE(face->property("hrBpm").toInt(), 89);
    QVERIFY(face->property("hrStale").toBool());

    // No heart rate available at all: shown as "--".
    const QString noHr = QString::fromUtf8(QJsonDocument(QJsonObject{
        {"version", 1}, {"available", true},
        {"day", QStringLiteral("2026-12-09")},
        {"steps", QJsonObject{{"available", true}, {"total", 3457}}}
    }).toJson(QJsonDocument::Compact));
    clock.setTime(clock.time().addSecs(60));
    health->replyHealth(noHr);
    QCOMPARE(face->property("hrBpm").toInt(), -1);
    QCOMPARE(face->findChild<QQuickItem *>(QStringLiteral("lowPowerHr"))
                 ->property("text").toString(), QStringLiteral("--"));
}

void TestAdaptiveUi::lowPowerFaceShowsATwelveHourClock_data()
{
    QTest::addColumn<QTime>("time");
    QTest::addColumn<bool>("twelveHour");
    QTest::addColumn<QString>("expected");
    QTest::newRow("evening") << QTime(18, 7) << true << QStringLiteral("6:07");
    QTest::newRow("morning") << QTime(9, 4) << true << QStringLiteral("9:04");
    QTest::newRow("midnight") << QTime(0, 5) << true << QStringLiteral("12:05");
    QTest::newRow("noon") << QTime(12, 30) << true << QStringLiteral("12:30");
    QTest::newRow("24 hour evening") << QTime(18, 7) << false << QStringLiteral("18:07");
    QTest::newRow("24 hour morning") << QTime(7, 4) << false << QStringLiteral("07:04");
}

void TestAdaptiveUi::lowPowerFaceShowsATwelveHourClock()
{
    QFETCH(QTime, time);
    QFETCH(bool, twelveHour);
    QFETCH(QString, expected);
    MockWallClock clock;
    clock.setTime(QDateTime(QDate(2026, 12, 9), time));
    MockConfigurationValue format;
    format.setValue(twelveHour);
    QQmlContext context(m_engine->rootContext());
    context.setContextProperty(QStringLiteral("wallClock"), &clock);
    context.setContextProperty(QStringLiteral("watchfacePreview"), true);
    context.setContextProperty(QStringLiteral("use12H"), &format);
    QQmlComponent component(m_engine, QUrl::fromLocalFile(
        QStringLiteral(LOWPOWER_WATCHFACE_QML)));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> face(
        qobject_cast<QQuickItem *>(component.create(&context)));
    QVERIFY2(face, qPrintable(component.errorString()));
    face->setSize(QSizeF(320, 360));
    QCOMPARE(face->findChild<QQuickItem *>(QStringLiteral("lowPowerTime"))
                 ->property("text").toString(), expected);
    QCOMPARE(face->findChild<QQuickItem *>(QStringLiteral("lowPowerAmPm"))
                 ->property("visible").toBool(), twelveHour);
}

void TestAdaptiveUi::stepFacesTreatAGapAsUnknownSteps_data()
{
    QTest::addColumn<QString>("filename");
    QTest::addColumn<QString>("health");
    QTest::addColumn<QString>("refresh");
    QTest::newRow("stride") << "020-stride.qml" << "strideHealth" << "refreshSteps";
    QTest::newRow("g-shock") << "022-gshock-lcd.qml" << "gshockLcdHealth" << "refreshSummary";
    QTest::newRow("low power") << "023-lowpower.qml" << "lowPowerHealth" << "refreshSummary";
}

void TestAdaptiveUi::stepFacesTreatAGapAsUnknownSteps()
{
    QFETCH(QString, filename);
    QFETCH(QString, health);
    QFETCH(QString, refresh);
    MockWallClock clock;
    clock.setTime(QDateTime(QDate(2026, 12, 9), QTime(10, 8)));
    clock.setEnabled(false);
    QQmlContext context(m_engine->rootContext());
    context.setContextProperty(QStringLiteral("wallClock"), &clock);
    context.setContextProperty(QStringLiteral("watchfacePreview"), false);
    context.setContextProperty(QStringLiteral("watchfaceVisible"), true);
    context.setContextProperty(QStringLiteral("displayAmbient"), false);
    const QDir faces(QFileInfo(QStringLiteral(STRIDE_WATCHFACE_QML)).absolutePath());
    QQmlComponent component(m_engine, QUrl::fromLocalFile(faces.filePath(filename)));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> face(
        qobject_cast<QQuickItem *>(component.create(&context)));
    QVERIFY2(face, qPrintable(component.errorString()));
    face->setSize(QSizeF(320, 360));
    auto *mock = face->findChild<MockDBusInterface *>(health);
    QVERIFY(mock);
    clock.setEnabled(true);

    auto stepsReply = [](bool available, int total, int sampleCount,
                         int gapSeconds, int gapWindows) {
        QJsonObject steps{{"available", available}, {"total", total},
                          {"sample_count", sampleCount}, {"latest_ts_ms", 0}};
        if (gapSeconds >= 0)
            steps.insert(QStringLiteral("gap_seconds"), gapSeconds);
        if (gapWindows >= 0)
            steps.insert(QStringLiteral("gap_windows"), gapWindows);
        return QString::fromUtf8(QJsonDocument(QJsonObject{
            {"version", 1}, {"available", available},
            {"day", QStringLiteral("2026-12-09")}, {"steps", steps}
        }).toJson(QJsonDocument::Compact));
    };
    auto reply = [&](const QString &json) {
        QMetaObject::invokeMethod(face.get(), qPrintable(refresh));
        mock->replyHealth(json);
        return face->property("todaySteps").toDouble();
    };

    // No step rows and no gap: a real 0.
    QCOMPARE(reply(stepsReply(false, 0, 0, 0, 0)), 0.0);
    QCOMPARE(reply(stepsReply(false, 0, 0, -1, -1)), 0.0);
    // powerd was off for part of the day: the steps are unknown, not 0.
    QCOMPARE(reply(stepsReply(false, 0, 0, 21600, 2)), -1.0);
    QCOMPARE(reply(stepsReply(false, 0, 0, 0, 1)), -1.0);
    QCOMPARE(reply(stepsReply(false, 0, 0, 600, 0)), -1.0);
    // Counted steps are still shown when a gap exists.
    QCOMPARE(reply(stepsReply(true, 120, 3, 21600, 2)), 120.0);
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
              QStringLiteral("019-*.qml"), QStringLiteral("021-*.qml"),
              QStringLiteral("022-*.qml"), QStringLiteral("023-*.qml")}, QDir::Files))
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

void TestAdaptiveUi::everyLauncherReturnsToWatchface_data()
{
    QTest::addColumn<QString>("file");
    QTest::addColumn<bool>("touch");
    const QDir launchers(QFileInfo(QStringLiteral(ADAPTIVE_QML_TEST)).dir()
                             .filePath(QStringLiteral("../src/applauncher")));
    const auto files = launchers.entryList({QStringLiteral("*.qml")}, QDir::Files);
    QVERIFY(files.size() >= 8);
    for (const auto &file : files) {
        QTest::newRow(qPrintable(file + QStringLiteral(" touch"))) << file << true;
        QTest::newRow(qPrintable(file + QStringLiteral(" mouse"))) << file << false;
    }
}

void TestAdaptiveUi::everyLauncherReturnsToWatchface()
{
    QFETCH(QString, file);
    QFETCH(bool, touch);
    auto *touchDevice = touch ? QTest::createTouchDevice() : nullptr;
    s_launchedApps.clear();
    s_launcherRecords.clear();
    for (int i = 0; i < 14; ++i) {
        const QString number = QString::number(i);
        s_launcherRecords.append({{"filePath", "/usr/share/applications/app" + number},
                                  {"title", "App " + number}, {"iconId", "ios-help"}});
    }
    const auto reset = qScopeGuard([] {
        s_launcherRecords.clear();
        s_launchedApps.clear();
    });
    QQmlComponent component(m_engine);
    component.setData(R"qml(
        import QtQuick 2.9
        import "qrc:/qml" as Shell
        import org.nemomobile.lipstick 0.1

        Shell.PanelsGrid {
            id: grid
            width: 320
            height: 360
            property string launcherFile
            property var launcher
            property bool displayAmbient: false
            property bool launcherColorOverride: false
            property bool fakePressed: false
            property color launcherCenterColor
            property color launcherOuterColor
            property QtObject indicator: QtObject {
                function animate() {}
                function animateFar() {}
            }
            readonly property QtObject leftIndicator: indicator
            readonly property QtObject rightIndicator: indicator
            readonly property QtObject topIndicator: indicator
            readonly property QtObject bottomIndicator: indicator
            readonly property QtObject alb: QtObject {
                function centerColor(path) { return "#888888" }
                function outerColor(path) { return "#000000" }
            }
            readonly property QtObject appLauncher: QtObject {
                property bool fakePressed: false
            }
            readonly property QtObject localeManager: QtObject {
                property string changesObserver: ""
            }
            property var launcherModel: LauncherModel {}
            Component { id: empty; Item {} }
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
                    source: "../src/applauncher/" + grid.launcherFile
                }
            }
            Component.onCompleted: {
                addPanel(0, 0, empty)
                addPanel(0, -1, empty)
                launcher = addPanel(0, 1, tiles)
            }
        }
    )qml", QUrl::fromLocalFile(QStringLiteral(ADAPTIVE_QML_TEST)));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> grid(qobject_cast<QQuickItem *>(
        component.createWithInitialProperties({{"launcherFile", file}})));
    QVERIFY2(grid, qPrintable(component.errorString()));
    grid->setParentItem(m_window->contentItem());
    grid->setZ(10);
    auto *launcher = grid->property("launcher").value<QObject *>();
    QTRY_VERIFY(launcher->property("item").value<QQuickItem *>());
    auto *item = launcher->property("item").value<QQuickItem *>();

    // The vertically scrolling view, if this launcher has one.
    QQuickItem *list = nullptr;
    auto candidates = item->findChildren<QQuickItem *>();
    candidates.prepend(item);
    for (auto *candidate : qAsConst(candidates)) {
        if (candidate->inherits("QQuickFlickable")
                && candidate->property("contentHeight").toReal() > candidate->height() + 1) {
            list = candidate;
            break;
        }
    }
    const bool wheel = file.contains(QStringLiteral("speed-dial"));

    const auto position = [&] { return grid->property("currentVerticalPos").toInt(); };
    // Swipes, then waits for the expected panel to come to rest.
    const auto swipe = [&](const char *step, QPoint from, QPoint to, int panel) {
        drag(m_window, from, to, touchDevice);
        const bool rested = QTest::qWaitFor([&] {
            return position() == panel
                && qFuzzyCompare(grid->property("contentY").toReal(), -360.0 * (panel + 1))
                && !(list && list->property("moving").toBool());
        }, 3000);
        QTest::qWait(60);
        if (!rested)
            qWarning("%s: panel %d, content at %g, list moving %d", step, position(),
                     grid->property("contentY").toReal(),
                     list && list->property("moving").toBool());
        return rested;
    };
    const auto open = [&](const char *step) {
        return swipe(step, QPoint(160, 280), QPoint(160, 90), 1);
    };

    // From the start of the list, a swipe down anywhere on the content.
    QVERIFY(open("open 1"));
    QVERIFY(swipe("leave from the start", QPoint(160, 180), QPoint(160, 340), 0));

    // A swipe with nowhere to go ends on an icon without opening it.
    QVERIFY(open("open 2"));
    QVERIFY(swipe("blocked swipe", QPoint(160, 300), QPoint(160, 60), 1));
    QCOMPARE(s_launchedApps, QStringList());

    if (list) {
        // Scrolled away from the start, a swipe down scrolls back instead.
        QTRY_VERIFY(!list->property("atYBeginning").toBool());
        QVERIFY(swipe("scroll on", QPoint(160, 300), QPoint(160, 60), 1));
        const qreal scrolled = list->property("contentY").toReal();
        QVERIFY(swipe("scroll back", QPoint(160, 180), QPoint(160, 260), 1));
        QVERIFY(list->property("contentY").toReal() < scrolled);
        QVERIFY(!list->property("atYBeginning").toBool());
        QCOMPARE(s_launchedApps, QStringList());
    }
    if (wheel) {
        // Turning the wheel by an icon does not block the way out afterwards.
        QVERIFY(swipe("turn the wheel", QPoint(273, 180), QPoint(240, 270), 1));
        QCOMPARE(s_launchedApps, QStringList());
        QVERIFY(swipe("leave the wheel", QPoint(160, 180), QPoint(160, 340), 0));
        // At the top of the wheel a swipe down is not a turn, icon or not.
        QVERIFY(open("open the wheel"));
        QVERIFY(swipe("leave from the top icon", QPoint(160, 90), QPoint(160, 330), 0));
    } else {
        QVERIFY(swipe("leave from the top edge", QPoint(160, 20), QPoint(160, 250), 0));
    }

    // A tap still opens an app. The Glances cards are not app icons.
    if (file.contains(QStringLiteral("glances")))
        return;
    QVERIFY(open("open 3"));
    const QPoint icon(wheel ? QPoint(160, 180) : QPoint(110, 150));
    if (touchDevice) {
        auto tap = QTest::touchEvent(m_window, touchDevice);
        tap.press(0, icon, m_window).commit();
        tap.release(0, icon, m_window).commit();
    } else {
        QTest::mouseClick(m_window, Qt::LeftButton, Qt::NoModifier, icon);
    }
    QTRY_COMPARE(s_launchedApps.size(), 1);
    QCOMPARE(position(), 1);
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

void TestAdaptiveUi::openPageSurvivesAShortScreenOff()
{
    QQmlComponent component(m_engine, QUrl(QStringLiteral("qrc:/qml/SettingsPanel.qml")));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> panel(qobject_cast<QQuickItem *>(component.create()));
    QVERIFY2(panel, qPrintable(component.errorString()));
    panel->setParentItem(m_settingsWindow->contentItem());
    const auto call = [&](const char *name) { return QMetaObject::invokeMethod(panel.get(), name); };
    const auto displayOff = [&](bool keep) {
        panel->setProperty("displayOn", false);
        return QMetaObject::invokeMethod(panel.get(), "displayTurnedOff", Q_ARG(QVariant, keep));
    };
    const auto displayOn = [&] {
        panel->setProperty("displayOn", true);
        return QMetaObject::invokeMethod(panel.get(), "displayTurningOn");
    };
    const auto open = [&] { return panel->property("active").toBool(); };
    m_fitnessHost.workoutActive = false;

    // Settings: hidden while dark, back on the next wake, gone once stale.
    QVERIFY(displayOn());
    QVERIFY(!panel->isVisible());
    QVERIFY(call("show"));
    QVERIFY(displayOff(true));
    QVERIFY(open());
    QVERIFY(!panel->isVisible());
    QVERIFY(displayOn());
    QVERIFY(open());
    QVERIFY(panel->isVisible());
    QCOMPARE(panel->x(), 0.0);
    QVERIFY(displayOff(true));
    QVERIFY(call("dropStalePage"));
    QVERIFY(displayOn());
    QVERIFY(!open());
    QVERIFY(!panel->isVisible());

    // The ambient display shows the watch face.
    QVERIFY(call("show"));
    QVERIFY(displayOff(false));
    QVERIFY(!open());

    // A glance was only looked at.
    QVERIFY(displayOn());
    emit m_glanceRegistry.glanceActivationRequested({{"id", "sleep"}, {"pageId", "sleep-overview"}});
    QVERIFY(open());
    QVERIFY(displayOff(true));
    QVERIFY(!open());

    // A running workout is never stale, whichever way it was opened.
    QVERIFY(displayOn());
    m_fitnessHost.workoutActive = true;
    emit m_fitnessHost.workoutActiveChanged();
    emit m_glanceRegistry.glanceActivationRequested({{"id", "start-workout"}, {"pageId", "workouts"}});
    QVERIFY(displayOff(true));
    QVERIFY(call("dropStalePage"));
    QVERIFY(displayOn());
    QVERIFY(open());
    QVERIFY(panel->isVisible());
    m_fitnessHost.workoutActive = false;
    emit m_fitnessHost.workoutActiveChanged();
    QVERIFY(call("dropStalePage"));
    QVERIFY(!open());
}

void TestAdaptiveUi::glanceDetailBackLeavesSettingsInsteadOfShowingTheMenu()
{
    ManualIncubation incubation(m_engine);
    QQmlComponent component(m_engine, QUrl(QStringLiteral("qrc:/qml/SettingsPanel.qml")));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    const std::unique_ptr<QQuickItem> panel(qobject_cast<QQuickItem *>(component.create()));
    QVERIFY2(panel, qPrintable(component.errorString()));
    panel->setParentItem(m_settingsWindow->contentItem());
    panel->setProperty("displayOn", true);

    QVERIFY(QMetaObject::invokeMethod(panel.get(), "show"));
    QVERIFY(incubation.run(
        [&] { return settingsRootMenu(panel.get()) != nullptr && incubation.incubatingObjectCount() == 0; },
        [] {}));
    const auto pageReady = [&] { return settingsLayerCount(panel.get()) > 0; };
    QVariant wentBack;

    // Opened from the glance list: the first back leaves Settings, and the
    // Settings menu is never what the user lands on.
    QVERIFY(QMetaObject::invokeMethod(
        panel.get(), "showPage", Q_ARG(QVariant, QStringLiteral("steps-detail"))));
    QVERIFY(incubation.run(pageReady, [] {}));
    QCOMPARE(settingsLayerCount(panel.get()), 1);
    QVERIFY(!settingsRootMenu(panel.get())->isVisible());
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "goBack", Q_RETURN_ARG(QVariant, wentBack)));
    QVERIFY(wentBack.toBool());
    QVERIFY(!settingsRootMenu(panel.get())->isVisible());
    QTRY_VERIFY(!panel->property("active").toBool());

    // The same page opened through the Settings menu keeps one pop per layer.
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "show"));
    QVERIFY(settingsRootMenu(panel.get())->isVisible());
    QVERIFY(QMetaObject::invokeMethod(
        settingsLayerStack(panel.get())->parent(), "openPage",
        Q_ARG(QVariant, QStringLiteral("steps-detail"))));
    QVERIFY(incubation.run(pageReady, [] {}));
    QVERIFY(QMetaObject::invokeMethod(panel.get(), "goBack", Q_RETURN_ARG(QVariant, wentBack)));
    QVERIFY(wentBack.toBool());
    QCOMPARE(settingsLayerCount(panel.get()), 0);
    QVERIFY(settingsRootMenu(panel.get())->isVisible());
    QVERIFY(panel->property("active").toBool());
}

namespace {

struct SoundPageFixture
{
    MockConfigurationValue preMute;
    MockConfigurationValue lastLevel;
    std::unique_ptr<QQuickItem> page;

    SoundPageFixture(QQmlEngine *engine, QQuickWindow *window,
                     bool available, int volume, int preMuteLevel,
                     int persistedLevel)
    {
        preMute.setKey(QStringLiteral("/desktop/bolide/pre-mute-level"));
        preMute.setValue(preMuteLevel);
        lastLevel.setKey(QStringLiteral("/desktop/bolide/last-volume"));
        lastLevel.setValue(persistedLevel);
        MockVolumeControl::s_initialAvailable = available;
        MockVolumeControl::s_initialVolume = volume;
        MockVolumeControl::s_requestAudioCalls = 0;
        MockVolumeControl::s_releaseAudioCalls = 0;
        QQmlComponent component(
            engine, QUrl(QStringLiteral("qrc:/qml/settings/SoundPage.qml")));
        page.reset(qobject_cast<QQuickItem *>(component.create()));
        if (!page)
            qWarning() << component.errorString();
        else {
            page->setParentItem(window->contentItem());
            page->setSize(QSizeF(320, 360));
            page->setZ(40);
        }
    }
    ~SoundPageFixture()
    {
        page.reset();
        MockVolumeControl::s_initialAvailable = true;
        MockVolumeControl::s_initialVolume = 50;
        preMute.setValue(80);
        lastLevel.setValue(0);
    }
};

}

void TestAdaptiveUi::soundPageNeverLooksDisabledAndAsksForAudioOnlyOnInteraction_data()
{
    QTest::addColumn<bool>("available");
    QTest::addColumn<int>("preMute");
    QTest::newRow("audio up, unmuted") << true << 0;
    QTest::newRow("audio up, muted") << true << 40;
    QTest::newRow("audio down, unmuted") << false << 0;
    QTest::newRow("audio down, muted") << false << 40;
}

void TestAdaptiveUi::soundPageNeverLooksDisabledAndAsksForAudioOnlyOnInteraction()
{
    QFETCH(bool, available);
    QFETCH(int, preMute);

    SoundPageFixture fixture(m_engine, m_window, available, 50, preMute, 50);
    QQuickItem *page = fixture.page.get();
    QVERIFY(page);

    // Opening the page alone never takes an audio lease.
    QCOMPARE(MockVolumeControl::s_requestAudioCalls, 0);

    auto *circle = findVisualItem(page, QStringLiteral("soundMuteButton"));
    auto *area = findVisualItem(page, QStringLiteral("soundMuteArea"));
    auto *icon = findVisualItem(page, QStringLiteral("soundMuteIcon"));
    auto *slider = findVisualItem(page, QStringLiteral("soundVolumeSlider"));
    auto *selector = findVisualItem(page, QStringLiteral("adaptiveSliderSelector"));
    QVERIFY(circle && area && icon && slider && selector);

    // Solid and live-looking whether or not PulseAudio is up.
    for (QQuickItem *item : {circle, icon, slider, area}) {
        QCOMPARE(item->opacity(), 1.0);
        QVERIFY(item->isEnabled());
        QVERIFY(item->isVisible());
    }
    QVERIFY(circle->width() >= 56);
    QCOMPARE(area->width(), circle->width());
    QCOMPARE(area->height(), circle->height());
    QVERIFY(circle->property("color").value<QColor>().alpha() == 255);
    QCOMPARE(circle->property("radius").toReal(), circle->width() / 2);
    // The level shown is the real one while audio is up and the persisted
    // one while it is down; here both agree.
    QCOMPARE(selector->property("value").toInt(), qMax(50, preMute));

    // Tapping mutes and keeps the level, or brings the kept level back.
    const QPoint tap = circle->mapToScene(
        QPointF(circle->width() / 2, circle->height() / 2)).toPoint();
    QTest::mouseClick(m_window, Qt::LeftButton, Qt::NoModifier, tap);
    QCOMPARE(MockVolumeControl::s_requestAudioCalls, 1);
    QCOMPARE(fixture.preMute.value().toInt(), preMute > 0 ? 0 : 50);
    QCOMPARE(MockVolumeControl::s_last->volume(), preMute);
    QCOMPARE(circle->opacity(), 1.0);

    // Editing the slider sets the level, clears the unmute level and asks again.
    QVERIFY(QMetaObject::invokeMethod(
        selector, "select", Q_ARG(QVariant, 70)));
    QCOMPARE(MockVolumeControl::s_requestAudioCalls, 2);
    QCOMPARE(MockVolumeControl::s_last->volume(), 70);
    QCOMPARE(fixture.preMute.value().toInt(), 0);
    QCOMPARE(fixture.lastLevel.value().toInt(), 70);
    QCOMPARE(circle->opacity(), 1.0);
    QCOMPARE(slider->opacity(), 1.0);
}

void TestAdaptiveUi::soundPageShowsTheLastLevelWhileAudioIsDown()
{
    SoundPageFixture fixture(m_engine, m_window, false, 0, 0, 60);
    QQuickItem *page = fixture.page.get();
    QVERIFY(page);
    auto *icon = findVisualItem(page, QStringLiteral("soundMuteIcon"));
    auto *selector = findVisualItem(page, QStringLiteral("adaptiveSliderSelector"));
    QVERIFY(icon && selector);

    // PulseAudio is down and reports 0, yet the page shows what was set last.
    QCOMPARE(selector->property("value").toInt(), 60);
    QCOMPARE(icon->property("name").toString(),
             QStringLiteral("ios-sound-indicator-mid"));
    QCOMPARE(MockVolumeControl::s_requestAudioCalls, 0);

    // Once PulseAudio is up its real value wins and is remembered.
    MockVolumeControl::s_last->setVolume(20);
    MockVolumeControl::s_last->setAvailable(true);
    QCOMPARE(selector->property("value").toInt(), 20);
    QCOMPARE(icon->property("name").toString(),
             QStringLiteral("ios-sound-indicator-low"));
    QCOMPARE(fixture.lastLevel.value().toInt(), 20);
    QCOMPARE(MockVolumeControl::s_requestAudioCalls, 0);

    // Going away again leaves the page showing the same level, not 0.
    MockVolumeControl::s_last->setAvailable(false);
    QCOMPARE(selector->property("value").toInt(), 20);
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
    qmlRegisterType<MockAboutSettings>(
        "org.nemomobile.systemsettings", 1, 0, "AboutSettings");
    qmlRegisterType<MockRadioControl>(
        "org.bolide.settings", 1, 0, "RadioControl");
    qmlRegisterType<MockBluetoothModel>(
        "org.bolide.settings", 1, 0, "BluetoothModel");
    qmlRegisterType<MockConnmanTechnologyModel>("Connman", 0, 2, "TechnologyModel");
    qmlRegisterType<MockConnmanObject>("Connman", 0, 2, "UserAgent");
    qmlRegisterType<MockConnmanObject>("Connman", 0, 2, "NetworkService");
    qmlRegisterType<MockConnmanObject>("Connman", 0, 2, "NetworkTechnology");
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
    qmlRegisterType<WallpaperStore>(
        "org.bolide.settings", 1, 0, "WallpaperStore");
    qmlRegisterType<TownSearch>("org.bolide.settings", 1, 0, "TownSearch");
    qmlRegisterType<MockSysInfo>(
        "org.bolide.settings", 1, 0, "SysInfo");
    qmlRegisterType<MockVolumeControl>(
        "org.bolide.settings", 1, 0, "VolumeControl");
    qmlRegisterType<MockWallClock>(
        "Nemo.Time", 1, 0, "WallClock");
    qmlRegisterType<MockLauncherModel>(
        "org.nemomobile.lipstick", 0, 1, "LauncherModel");
    qmlRegisterType<QObject>("org.bolide.launcher", 1, 0, "NotificationSnoozer");
    qmlRegisterType<MockTileControl>("org.bolide.launcher", 1, 0, "AppLauncher");
    qmlRegisterType<MockTileControl>("org.bolide.settings", 1, 0, "MusicControl");
    qmlRegisterType<MockTileControl>("org.bolide.settings", 1, 0, "AirplaneControl");
    qmlRegisterType<MockTileControl>("Nemo.Ngf", 1, 0, "NonGraphicalFeedback");
    qmlRegisterType<MockTileControl>(
        "org.nemomobile.systemsettings", 1, 0, "ProfileControl");
    qmlRegisterType<MockNotificationListModel>(
        "org.nemomobile.lipstick", 0, 1, "NotificationListModel");
    qmlRegisterType<MockAgendaModel>(
        "org.nemomobile.calendar", 1, 0, "AgendaModel");
    qmlRegisterType<MockAlarmsModel>("Nemo.Alarms", 1, 0, "AlarmsModel");
    qmlRegisterSingletonType<MockFileInfo>(
        "org.asteroid.utils", 1, 0, "FileInfo",
        [](QQmlEngine *, QJSEngine *) {
            return static_cast<QObject *>(new MockFileInfo);
        });
    qmlRegisterSingletonType(
        QUrl::fromLocalFile(QStringLiteral(SHELL_UI_SCALE_QML)),
        "org.bolide.shellui", 1, 0, "UiScale");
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
