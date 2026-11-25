#ifndef POWERDDISPLAYTRANSPORT_H
#define POWERDDISPLAYTRANSPORT_H

#include <QJsonObject>
#include <QObject>
#include <QString>

class PowerdDisplayTransport : public QObject
{
    Q_OBJECT

public:
    explicit PowerdDisplayTransport(QObject *parent = nullptr);
    ~PowerdDisplayTransport() override = default;

    virtual bool available() const = 0;
    virtual quint64 requestState() = 0;
    virtual quint64 setPolicy(const QJsonObject &policy) = 0;
    virtual quint64 requestDisplay(bool on) = 0;
    virtual quint64 acquireInputLease(const QString &purpose, int ttlMs) = 0;
    virtual quint64 renewInputLease(const QString &leaseId, int ttlMs) = 0;
    virtual quint64 releaseInputLease(const QString &leaseId) = 0;

signals:
    void availabilityChanged(bool available);
    void stateReceived(quint64 requestId, const QJsonObject &state);
    void stateChanged(const QJsonObject &state);
    void operationFinished(quint64 requestId, const QJsonObject &result);
};

#endif
