#ifndef FITNESSRUNTIMEADAPTER_H
#define FITNESSRUNTIMEADAPTER_H

#include "fitnessruntimebackend.h"

#include <QPointer>

namespace BolideFitness {
class FitnessRuntime;
}

class QQuickWindow;

class FitnessRuntimeAdapter final : public FitnessRuntimeBackend
{
    Q_OBJECT

public:
    explicit FitnessRuntimeAdapter(QObject *parent = nullptr);
    ~FitnessRuntimeAdapter() override;

    bool initialize() override;
    void shutdown() override;
    void attachWindow(QQuickWindow *window) override;
    QUrl qmlEntryUrl() const override;
    QUrl glanceCardUrl() const override;
    void setDisplayVisible(bool visible) override;
    void refreshGlances() override;
    bool workoutActive() const override;

private:
    BolideFitness::FitnessRuntime *m_runtime;
    QPointer<QQuickWindow> m_window;
};

#endif // FITNESSRUNTIMEADAPTER_H
