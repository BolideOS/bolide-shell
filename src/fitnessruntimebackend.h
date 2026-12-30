#ifndef FITNESSRUNTIMEBACKEND_H
#define FITNESSRUNTIMEBACKEND_H

#include <QObject>
#include <QUrl>

class QQuickWindow;

class FitnessRuntimeBackend : public QObject
{
    Q_OBJECT

public:
    explicit FitnessRuntimeBackend(QObject *parent = nullptr);
    ~FitnessRuntimeBackend() override = default;

    virtual bool initialize() = 0;
    virtual void shutdown() = 0;
    virtual void attachWindow(QQuickWindow *window) = 0;
    virtual QUrl qmlEntryUrl() const = 0;
    virtual QUrl glanceCardUrl() const = 0;
    virtual void setDisplayVisible(bool visible) = 0;
    virtual void refreshGlances()
    {
    }
    virtual bool workoutActive() const
    {
        return false;
    }

signals:
    void workoutActiveChanged();
};

#endif // FITNESSRUNTIMEBACKEND_H
