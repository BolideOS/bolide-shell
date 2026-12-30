#include "fitnessruntimeadapter.h"

#include <fitnessruntime.h>

#include <QCoreApplication>
#include <QGuiApplication>
#include <QQuickWindow>

FitnessRuntimeAdapter::FitnessRuntimeAdapter(QObject *parent)
    : FitnessRuntimeBackend(parent)
    , m_runtime(nullptr)
{
}

FitnessRuntimeAdapter::~FitnessRuntimeAdapter()
{
    shutdown();
}

bool FitnessRuntimeAdapter::initialize()
{
    if (m_runtime)
        return true;

    m_runtime = new BolideFitness::FitnessRuntime(
        BolideFitness::FitnessRuntime::Options::fromEnvironment(),
        this);
    connect(m_runtime, &BolideFitness::FitnessRuntime::workoutActiveChanged,
            this, &FitnessRuntimeBackend::workoutActiveChanged);
    if (m_runtime->initialize()) {
        attachWindow(m_window);
        setDisplayVisible(false);
        return true;
    }

    delete m_runtime;
    m_runtime = nullptr;
    return false;
}

void FitnessRuntimeAdapter::shutdown()
{
    if (!m_runtime)
        return;
    m_runtime->shutdown();
    m_runtime->deleteLater();
    m_runtime = nullptr;
}

void FitnessRuntimeAdapter::attachWindow(QQuickWindow *window)
{
    m_window = window;
    if (!m_runtime || !m_window)
        return;

    m_runtime->attachWindow(m_window);

    // The shell owns display and view activity. Keep FitnessRuntime's frame
    // handshake, but prevent its window-level visibility callbacks from
    // overriding the shell's view gating.
    disconnect(m_window, nullptr, m_runtime, nullptr);
    if (QGuiApplication *application =
            qobject_cast<QGuiApplication*>(
                QCoreApplication::instance())) {
        disconnect(application, nullptr, m_runtime, nullptr);
    }
    connect(
        m_window, &QQuickWindow::frameSwapped,
        m_runtime,
        &BolideFitness::FitnessRuntime::firstFramePresented,
        Qt::UniqueConnection);
}

QUrl FitnessRuntimeAdapter::qmlEntryUrl() const
{
    return BolideFitness::FitnessRuntime::qmlEntryUrl();
}

QUrl FitnessRuntimeAdapter::glanceCardUrl() const
{
    return BolideFitness::FitnessRuntime::glanceCardQmlEntryUrl();
}

void FitnessRuntimeAdapter::setDisplayVisible(bool visible)
{
    if (m_runtime)
        m_runtime->setDisplayVisible(visible);
}

bool FitnessRuntimeAdapter::workoutActive() const
{
    return m_runtime && m_runtime->workoutActive();
}

void FitnessRuntimeAdapter::refreshGlances()
{
    if (m_runtime)
        m_runtime->refreshGlances();
}
