/*
 * Bluetooth devices for the quick panel tile and the Settings page.
 *
 * Replaces qml-asteroid's BluetoothStatus, which asks BlueZ synchronously on
 * the GUI thread (a blocking GetManagedObjects plus an introspecting
 * QDBusInterface on every property change) and froze the whole shell whenever
 * bluetoothd was busy, for instance while a speaker connected and audio was
 * streaming. Everything here is an asynchronous call or a signal, so a slow or
 * stuck bluetoothd can only make this model late, never the UI.
 *
 * BlueZ is demand-gated by powerd and only exists while the radio is on. The
 * model never starts it: it follows the org.bluez name, empties itself when
 * it goes away and reloads when it returns. Turning the radio on or off is
 * RadioControl's job.
 *
 * Discovery is the expensive part for the battery, so it only runs while
 * `scanning` is set (the Bluetooth page is open), stops on its own after
 * ScanTimeoutMs, stops before a pair/connect attempt and stops when the model
 * goes away.
 *
 * A2DP speakers need PulseAudio, which is demand-gated off too (BlueZ's A2DP
 * endpoint is PulseAudio's). Connecting one therefore goes through
 * BluetoothAudioHold, which brings the audio stack up first and keeps it up
 * for a short grace period.
 */

#ifndef BLUETOOTHMODEL_H
#define BLUETOOTHMODEL_H

#include <QAbstractListModel>
#include <QDBusConnection>
#include <QDBusObjectPath>
#include <QDBusServiceWatcher>
#include <QMap>
#include <QStringList>
#include <QTimer>
#include <QVariantMap>

#include <functional>

class BluetoothAudioHold;

typedef QMap<QString, QVariantMap> BluezInterfaces;
typedef QMap<QDBusObjectPath, BluezInterfaces> BluezObjects;
Q_DECLARE_METATYPE(BluezInterfaces)
Q_DECLARE_METATYPE(BluezObjects)

class BluetoothModel : public QAbstractListModel
{
    Q_OBJECT
    // bluetoothd is on the bus and has an adapter.
    Q_PROPERTY(bool available READ available NOTIFY availableChanged)
    // The adapter is powered.
    Q_PROPERTY(bool powered READ powered NOTIFY poweredChanged)
    // At least one device is connected.
    Q_PROPERTY(bool connected READ connected NOTIFY connectedChanged)
    // The page wants nearby devices; discovery runs while this is set.
    Q_PROPERTY(bool scanning READ scanning WRITE setScanning
               NOTIFY scanningChanged)
    // The adapter is actively discovering right now.
    Q_PROPERTY(bool discovering READ discovering NOTIFY discoveringChanged)
    // "pair-failed", "connect-failed" or "disconnect-failed" after the last
    // action failed; empty otherwise.
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)

public:
    enum Role {
        NameRole = Qt::UserRole + 1,
        AddressRole,
        PairedRole,
        ConnectedRole,
        // "pairing", "connecting", "disconnecting", "connected", "paired" or
        // "available".
        StatusRole,
        HeartRateStrapRole
    };

    static constexpr int ScanTimeoutMs = 45000;

    // QML construction: talks to BlueZ over the system bus.
    explicit BluetoothModel(QObject *parent = nullptr);
    explicit BluetoothModel(const QDBusConnection &bus,
                            QObject *parent = nullptr);
    ~BluetoothModel() override;

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    bool available() const { return m_available; }
    bool powered() const { return m_powered; }
    bool connected() const { return m_connected; }
    bool scanning() const { return m_scanning; }
    bool discovering() const { return m_discovering; }
    QString lastError() const { return m_lastError; }

    void setScanning(bool on);

    // Taps a row: disconnects a connected device, connects a paired one and
    // pairs (then trusts and connects) a new one. A heart rate strap is only
    // reported: it needs no pairing, and powerd connects it for workouts.
    Q_INVOKABLE void activate(int row);
    // Restarts the scan after it timed out or was stopped for a connection.
    Q_INVOKABLE void rescan();

    // Tests substitute a hold with a fake powerd and PulseAudio and shorten
    // the scan timeout and the connect retry delay.
    void setAudioHold(BluetoothAudioHold *hold) { m_audioHold = hold; }
    void setConnectRetryDelay(int ms) { m_connectRetryMs = ms; }
    void setScanTimeout(int ms) { m_scanTimer.setInterval(ms); }

signals:
    void availableChanged();
    void poweredChanged();
    void connectedChanged();
    void scanningChanged();
    void discoveringChanged();
    void lastErrorChanged();
    void heartRateStrapChosen(const QString &address, const QString &name);

private slots:
    void onPropertiesChanged(const QDBusMessage &message);
    void onInterfacesAdded(const QDBusMessage &message);
    void onInterfacesRemoved(const QDBusMessage &message);

private:
    struct Device {
        QString path;
        QString address;
        QString name;
        QString alias;
        QString busy;
        QStringList uuids;
        bool paired = false;
        bool connected = false;
    };

    static bool listed(const Device &device);
    static bool before(const Device &a, const Device &b);
    static QString displayName(const Device &device);
    static QString statusOf(const Device &device);
    static bool offers(const Device &device, const QString &service);
    static bool isAudioSink(const Device &device);
    static bool isHeartRateStrap(const Device &device);

    void refresh();
    void reset();
    void addObject(const QString &path, const BluezInterfaces &interfaces);
    void applyAdapter(const QVariantMap &properties);
    void applyDevice(const QString &path, const QVariantMap &properties);
    void removeDevice(const QString &path);
    void sync(const QString &path);
    void updateConnected();
    void setAvailable(bool available);
    void setPowered(bool powered);
    void setDiscovering(bool discovering);
    void setLastError(const QString &error);
    void setBusy(const QString &path, const QString &busy);

    void startDiscovery();
    void stopDiscovery();
    void pauseScan();
    void onScanTimeout();

    void deviceCall(const QString &path, const QString &method,
                    const QString &busy, int timeoutMs,
                    const QString &failure,
                    std::function<void()> onSuccess,
                    std::function<void()> onFailure = nullptr,
                    int retries = 0);
    void pairDevice(const QString &path);
    void connectDevice(const QString &path);
    BluetoothAudioHold *audioHold();

    QDBusConnection m_bus;
    QDBusServiceWatcher m_watcher;
    QTimer m_scanTimer;
    BluetoothAudioHold *m_audioHold = nullptr;
    int m_connectRetryMs = 2500;
    QMap<QString, Device> m_devices;
    QStringList m_rows;
    QString m_adapterPath;
    QString m_lastError;
    bool m_available = false;
    bool m_powered = false;
    bool m_connected = false;
    bool m_scanning = false;
    bool m_discovering = false;
    // The scan ran out or was paused for a connection; stays off until
    // rescan() so a property change cannot silently restart it.
    bool m_scanExpired = false;
    bool m_startPending = false;
    // We hold a BlueZ discovery session that we must release.
    bool m_discoveryOwned = false;
    quint64 m_generation = 0;
};

#endif
