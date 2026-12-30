#ifndef FITNESSSHELLHOST_H
#define FITNESSSHELLHOST_H

#include <QElapsedTimer>
#include <QObject>
#include <QPointer>
#include <QString>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>

class FitnessRuntimeBackend;
class QQmlComponent;
class QQmlEngine;
class QQuickWindow;

class FitnessShellHost : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)
    Q_PROPERTY(QUrl qmlEntryUrl READ qmlEntryUrl CONSTANT)
    Q_PROPERTY(QUrl glanceCardUrl READ glanceCardUrl CONSTANT)
    Q_PROPERTY(QQmlComponent *preparedFitnessComponent
               READ preparedFitnessComponent
               NOTIFY preparedFitnessComponentReadyChanged)
    Q_PROPERTY(bool preparedFitnessComponentReady
               READ preparedFitnessComponentReady
               NOTIFY preparedFitnessComponentReadyChanged)
    Q_PROPERTY(bool viewActive READ viewActive NOTIFY viewActiveChanged)
    Q_PROPERTY(bool workoutActive
               READ workoutActive NOTIFY workoutActiveChanged)
    Q_PROPERTY(QVariantMap activeGlance
               READ activeGlance NOTIFY activeGlanceChanged)

public:
    explicit FitnessShellHost(
        FitnessRuntimeBackend *backend, QObject *parent = nullptr);

    bool ready() const;
    QString error() const;
    QUrl qmlEntryUrl() const;
    QUrl glanceCardUrl() const;
    QQmlComponent *preparedFitnessComponent() const;
    bool preparedFitnessComponentReady() const;
    QVariantMap activeGlance() const;
    bool viewActive() const;
    bool workoutActive() const;

    Q_INVOKABLE bool preload();
    Q_INVOKABLE void setDisplayOn(bool on);
    Q_INVOKABLE void setViewActive(bool active);
    Q_INVOKABLE void openGlance(const QVariantMap &data);
    Q_INVOKABLE void closeGlance();
    Q_INVOKABLE void markWorkoutsViewReady();
    Q_INVOKABLE void refreshGlances();
    Q_INVOKABLE void ensureGlancePublisher();
    Q_INVOKABLE void scheduleGlanceRefresh();
    Q_INVOKABLE void cancelGlanceRefresh();
    void prepareFitnessComponent(QQmlEngine *engine);
    Q_INVOKABLE void requestWorkoutsPage();
    void requestGlancesPage();
    void attachWindow(QQuickWindow *window);

signals:
    void readyChanged();
    void errorChanged();
    void viewActiveChanged();
    void workoutActiveChanged();
    void activeGlanceChanged();
    void workoutsPageRequested();
    void glancesPageRequested();
    void preparedFitnessComponentReadyChanged();

private:
    bool ensureRuntimeReady();
    void updateRuntimeVisibility();

    FitnessRuntimeBackend *m_backend;
    bool m_ready;
    bool m_displayOn;
    bool m_viewActive;
    QString m_error;
    QVariantMap m_activeGlance;
    QPointer<QQuickWindow> m_window;
    QPointer<QQmlEngine> m_qmlEngine;
    QQmlComponent *m_preparedFitnessComponent;
    QElapsedTimer m_workoutsNavigationTimer;
    QTimer m_glanceRefreshTimer;
};

#endif // FITNESSSHELLHOST_H
