#include "fitnessshellhost.h"

#include "fitnessruntimebackend.h"

#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickWindow>

FitnessShellHost::FitnessShellHost(
    FitnessRuntimeBackend *backend, QObject *parent)
    : QObject(parent)
    , m_backend(backend)
    , m_ready(false)
    , m_displayOn(false)
    , m_viewActive(false)
    , m_preparedFitnessComponent(nullptr)
{
    if (m_backend) {
        m_backend->setParent(this);
        connect(m_backend, &FitnessRuntimeBackend::workoutActiveChanged,
                this, &FitnessShellHost::workoutActiveChanged);
    }
    m_glanceRefreshTimer.setSingleShot(true);
    m_glanceRefreshTimer.setInterval(700);
    connect(&m_glanceRefreshTimer, &QTimer::timeout,
            this, &FitnessShellHost::refreshGlances);
}

bool FitnessShellHost::ready() const
{
    return m_ready;
}

QString FitnessShellHost::error() const
{
    return m_error;
}

QUrl FitnessShellHost::qmlEntryUrl() const
{
    return m_backend ? m_backend->qmlEntryUrl() : QUrl();
}

QUrl FitnessShellHost::glanceCardUrl() const
{
    return m_backend ? m_backend->glanceCardUrl() : QUrl();
}

QQmlComponent *FitnessShellHost::preparedFitnessComponent() const
{
    return m_preparedFitnessComponent;
}

bool FitnessShellHost::preparedFitnessComponentReady() const
{
    return m_preparedFitnessComponent
        && m_preparedFitnessComponent->isReady();
}

QVariantMap FitnessShellHost::activeGlance() const
{
    return m_activeGlance;
}

bool FitnessShellHost::viewActive() const
{
    return m_viewActive;
}

bool FitnessShellHost::workoutActive() const
{
    return m_backend && m_backend->workoutActive();
}

bool FitnessShellHost::preload()
{
    if (!ensureRuntimeReady())
        return false;
    prepareFitnessComponent(m_qmlEngine);
    return true;
}

bool FitnessShellHost::ensureRuntimeReady()
{
    if (m_ready)
        return true;
    if (!m_displayOn) {
        if (!m_error.isEmpty()) {
            m_error.clear();
            emit errorChanged();
        }
        return false;
    }
    if (!m_backend || !m_backend->initialize()) {
        const QString error =
            QStringLiteral("Fitness runtime initialization failed");
        if (m_error != error) {
            m_error = error;
            emit errorChanged();
        }
        return false;
    }

    m_ready = true;
    if (!m_error.isEmpty()) {
        m_error.clear();
        emit errorChanged();
    }
    emit readyChanged();
    updateRuntimeVisibility();
    return true;
}

void FitnessShellHost::attachWindow(QQuickWindow *window)
{
    m_window = window;
    if (m_backend)
        m_backend->attachWindow(window);
}

void FitnessShellHost::setDisplayOn(bool on)
{
    if (m_displayOn == on)
        return;
    m_displayOn = on;
    if (!on) {
        m_glanceRefreshTimer.stop();
        setViewActive(false);
    }
    updateRuntimeVisibility();
}

void FitnessShellHost::setViewActive(bool active)
{
    const bool next = m_ready && m_displayOn && active;
    if (m_viewActive == next)
        return;
    m_viewActive = next;
    updateRuntimeVisibility();
    emit viewActiveChanged();
}

void FitnessShellHost::openGlance(const QVariantMap &data)
{
    if (m_activeGlance == data)
        return;
    m_activeGlance = data;
    emit activeGlanceChanged();
}

void FitnessShellHost::closeGlance()
{
    if (m_activeGlance.isEmpty())
        return;
    m_activeGlance.clear();
    emit activeGlanceChanged();
}

void FitnessShellHost::prepareFitnessComponent(QQmlEngine *engine)
{
    if (!engine)
        return;
    m_qmlEngine = engine;
    if (!m_ready || m_preparedFitnessComponent)
        return;
    m_preparedFitnessComponent =
        new QQmlComponent(m_qmlEngine, this);
    connect(
        m_preparedFitnessComponent,
        &QQmlComponent::statusChanged,
        this,
        [this](QQmlComponent::Status status) {
            if (status == QQmlComponent::Error) {
                qCritical().noquote()
                    << "FitnessShellHost: component preparation failed:"
                    << m_preparedFitnessComponent->errorString();
                return;
            }
            if (status == QQmlComponent::Ready) {
                qInfo(
                    "[SHELL] Prepared Fitness component ready");
                emit preparedFitnessComponentReadyChanged();
            }
        });
    m_preparedFitnessComponent->loadUrl(
        qmlEntryUrl(), QQmlComponent::Asynchronous);
}

void FitnessShellHost::requestWorkoutsPage()
{
    closeGlance();
    m_workoutsNavigationTimer.restart();
    emit workoutsPageRequested();
}

void FitnessShellHost::requestGlancesPage()
{
    emit glancesPageRequested();
}

void FitnessShellHost::refreshGlances()
{
    if (!m_displayOn)
        return;
    if (!ensureRuntimeReady())
        return;
    if (m_backend)
        m_backend->refreshGlances();
}

// The Fitness runtime starts lazily and publishes the glance records when it
// does, so a detail screen opened right after boot finds none. It asks for
// the start here, once, because the user opened it; nothing on the wake path
// calls this.
void FitnessShellHost::ensureGlancePublisher()
{
    ensureRuntimeReady();
}

// The Glances page was shown. The Fitness runtime is the only publisher of
// the Fitness cards and starts lazily, so without this they stay empty after
// boot until a detail opens. The start is deferred (one-shot, restarted per
// visit) until the swipe has settled, is dropped if the page is left or the
// display turns off first, and never runs on the wake path.
void FitnessShellHost::scheduleGlanceRefresh()
{
    if (m_displayOn)
        m_glanceRefreshTimer.start();
}

void FitnessShellHost::cancelGlanceRefresh()
{
    m_glanceRefreshTimer.stop();
}

void FitnessShellHost::markWorkoutsViewReady()
{
    if (!m_workoutsNavigationTimer.isValid())
        return;
    qInfo(
        "[SHELL] Fitness view ready marker in %lldms",
        static_cast<long long>(
            m_workoutsNavigationTimer.elapsed()));
    if (m_window)
        m_window->update();
}

void FitnessShellHost::updateRuntimeVisibility()
{
    if (m_backend)
        m_backend->setDisplayVisible(m_ready && m_displayOn && m_viewActive);
}
