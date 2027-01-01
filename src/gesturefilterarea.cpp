/*
 * Copyright (C) 2017 Florent Revest <revestflo@gmail.com>
 * All rights reserved.
 *
 * You may use this file under the terms of BSD license as follows:
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions are met:
 *     * Redistributions of source code must retain the above copyright
 *       notice, this list of conditions and the following disclaimer.
 *     * Redistributions in binary form must reproduce the above copyright
 *       notice, this list of conditions and the following disclaimer in the
 *       documentation and/or other materials provided with the distribution.
 *     * Neither the name of the author nor the
 *       names of its contributors may be used to endorse or promote products
 *       derived from this software without specific prior written permission.
 *
 * THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
 * WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
 * DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDERS OR CONTRIBUTORS BE LIABLE FOR
 * ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
 * (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
 * LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
 * ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
 * (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
 * SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
 */

#include "gesturefilterarea.h"

#include <QDebug>
#include <QPointer>
#include <QQuickWindow>
#include <QScreen>
#include <QtGlobal>

// Press-and-hold diagnostics. Logged only when a hold fires or is blocked, so
// ordinary taps and swipes never write to the journal.
#define HOLD_LOG(fmt, ...) \
    qWarning("[HOLD] " fmt, ##__VA_ARGS__)

GestureFilterArea::GestureFilterArea(QQuickItem *parent) : QQuickItem(parent)
{
    setFiltersChildMouseEvents(true);
    setAcceptedMouseButtons(Qt::LeftButton);
    m_toLeftAllowed = true;
    m_toRightAllowed = true;
    m_toBottomAllowed = true;
    m_toTopAllowed = true;

    m_threshold = width()*0.01;
    m_pressAndHoldTimer = new QTimer(this);
    m_pressAndHoldTimer->setSingleShot(true);
    m_pressAndHoldTimer->setTimerType(Qt::PreciseTimer);
    connect(
        m_pressAndHoldTimer, &QTimer::timeout, this, [this]() {
            if (!m_pressAndHoldEnabled || !isEnabled() || !isVisible()
                    || !m_pressed || !m_tracing || m_holdEmitted) {
                HOLD_LOG("timer fired but blocked: enabled=%d itemEnabled=%d "
                         "visible=%d pressed=%d tracing=%d emitted=%d",
                         m_pressAndHoldEnabled, isEnabled(), isVisible(),
                         m_pressed, m_tracing, m_holdEmitted);
                return;
            }
            m_holdEmitted = true;
            HOLD_LOG("timer fired t=%lldms maxDrift=%.1f: emit pressAndHold",
                     m_pressClock.isValid() ? m_pressClock.elapsed() : -1LL,
                     m_maxDrift);
            grabMouse();
            emit pressAndHold(m_startPos.x(), m_startPos.y());
        });
}

void GestureFilterArea::stopHoldTimer(const char *why)
{
    Q_UNUSED(why)
    m_pressAndHoldTimer->stop();
}

void GestureFilterArea::geometryChanged(const QRectF &newGeometry, const QRectF &oldGeometry)
{
    m_threshold = newGeometry.width()*0.01;
    QQuickItem::geometryChanged(newGeometry, oldGeometry);
}

bool GestureFilterArea::childMouseEventFilter(QQuickItem *i, QEvent *e)
{
    if (!isVisible() || !isEnabled()) {
        return QQuickItem::childMouseEventFilter(i, e);
    }

    switch (e->type()) {
    case QEvent::MouseButtonPress:
        emit touchPressed();
        if (m_scrollAware)
            setDownOverride(downwardOwner(i));
        return filterMouseEvent(i, static_cast<QMouseEvent *>(e));
    case QEvent::MouseMove:
    case QEvent::MouseButtonRelease:
        return filterMouseEvent(i, static_cast<QMouseEvent *>(e));
    case QEvent::UngrabMouse:
        if (m_tracing && !m_holdEmitted) {
            stopHoldTimer("child ungrab");
            // A Flickable starts dragging before this area has a direction.
            // Keep tracing: at its start, a downward drag is still ours.
            if (!m_scrollAware)
                m_pressed = false;
        }
        break;
    default:
        break;
    }

    return QQuickItem::childMouseEventFilter(i, e);
}

void GestureFilterArea::mousePressEvent(QMouseEvent *event) {
    if (!isEnabled() || !(event->button() & acceptedMouseButtons())) {
        QQuickItem::mousePressEvent(event);
    } else {
        emit touchPressed();
        if (m_scrollAware && event->localPos().y() < m_topEdge)
            setDownOverride(Down::Allowed);
        m_pressed = true;
        m_velocityX = 0;
        m_velocityY = 0;
        m_tracing = true;
        m_horizontal = false;
        m_prevPos = event->localPos();
        m_startPos = event->localPos();
        m_prevTimestamp = event->timestamp();
        m_counter = 0;
        m_holdEmitted = false;
        m_maxDrift = 0;
        m_pressClock.start();
        if (m_pressAndHoldEnabled)
            m_pressAndHoldTimer->start(m_pressAndHoldInterval);
    }
}

void GestureFilterArea::mouseMoveEvent(QMouseEvent *event) {
    if (!isEnabled() || !m_pressed || m_holdEmitted) {
        stopHoldTimer("move without press");
        QQuickItem::mouseMoveEvent(event);
        return;
    }
    m_counter++;

    qreal deltaX = event->localPos().x() - m_prevPos.x();
    qreal deltaY = event->localPos().y() - m_prevPos.y();
    const QPointF totalDelta = event->localPos() - m_startPos;
    // Motion too small for a swipe must not cancel a hold.
    const qreal dispThreshold = m_threshold * 5;
    const qreal drift = qMax(qAbs(totalDelta.x()), qAbs(totalDelta.y()));
    m_maxDrift = qMax(m_maxDrift, drift);
    if (drift > dispThreshold)
        stopHoldTimer("drift over threshold");

    // Use time-based velocity (px per ~16ms frame) to normalize across
    // different event frequencies (QEMU USB tablet ~1000Hz vs real touch ~60-120Hz)
    ulong ts = event->timestamp();
    qreal dt = (ts > m_prevTimestamp) ? (qreal)(ts - m_prevTimestamp) : 1.0;
    if (dt < 0.001) dt = 1.0;  // guard against zero/negative
    qreal instantVx = deltaX / dt * 16.0;
    qreal instantVy = deltaY / dt * 16.0;

    const qreal alpha = 0.4;
    if (m_counter == 1) {
        m_velocityX = instantVx;
        m_velocityY = instantVy;
    } else {
        m_velocityX = alpha * instantVx + (1.0 - alpha) * m_velocityX;
        m_velocityY = alpha * instantVy + (1.0 - alpha) * m_velocityY;
    }
    m_prevTimestamp = ts;

    if(m_tracing && m_counter >= 3) {
        // Use total displacement from start for swipe direction detection,
        // not per-event velocity (which is too small with high-frequency events)
        const qreal totalDx = totalDelta.x();
        const qreal totalDy = totalDelta.y();

        if (abs(totalDx) > abs(totalDy)) {
            if(totalDx > dispThreshold) {
                m_tracing = false;
                if(m_toRightAllowed) {
                    m_horizontal = true;
                    grabMouse();
                }
                else
                    m_pressed = false;
            } else if(totalDx < -dispThreshold) {
                m_tracing = false;
                if(m_toLeftAllowed) {
                    m_horizontal = true;
                    grabMouse();
                }
                else
                    m_pressed = false;
            }
        } else {
            if(totalDy > dispThreshold) {
                m_tracing = false;
                if(toBottomAllowed()) {
                    m_horizontal = false;
                    takeOverFromList();
                }
                else
                    m_pressed = false;
            } else if(totalDy < -dispThreshold) {
                m_tracing = false;
                if(m_toTopAllowed) {
                    m_horizontal = false;
                    grabMouse();
                }
                else
                    m_pressed = false;
            }
        }
    } else if(m_pressed && !m_tracing) {
        // Only emit movement AFTER direction is committed — prevents cross-axis jitter
        qreal delta;
        if(m_horizontal)
            delta = event->localPos().x() - m_prevPos.x();
        else
            delta = event->localPos().y() - m_prevPos.y();

        emit swipeMoved(m_horizontal, delta);
    }
    m_prevPos = event->localPos();
}

void GestureFilterArea::mouseReleaseEvent(QMouseEvent *event) {
    stopHoldTimer("release");
    if (!isEnabled() || !m_pressed) {
        QQuickItem::mouseReleaseEvent(event);
    } else {
        // If still tracing (direction not committed), determine direction
        // from total displacement so PanelsGrid can still snap
        if (m_tracing) {
            qreal totalDx = event->localPos().x() - m_startPos.x();
            qreal totalDy = event->localPos().y() - m_startPos.y();
            m_horizontal = qAbs(totalDx) > qAbs(totalDy);
        }
        qreal currVel;
        if(m_horizontal)
            currVel = m_velocityX;
        else
            currVel = m_velocityY;
        if (!m_holdEmitted)
            emit swipeReleased(m_horizontal, currVel, m_tracing);
        m_pressed = false;
        if (window() && window()->mouseGrabberItem() == this)
            ungrabMouse();
    }
    setDownOverride(Down::Default);
}

bool GestureFilterArea::filterMouseEvent(QQuickItem *item, QMouseEvent *event) {
    QPointF localPos = mapFromScene(event->windowPos());

    if (contains(localPos)) {
        QMouseEvent mouseEvent(event->type(), localPos, event->windowPos(), event->screenPos(),
                               event->button(), event->buttons(), event->modifiers());
        mouseEvent.setAccepted(false);

        const bool holdRelease =
            event->type() == QEvent::MouseButtonRelease
            && m_holdEmitted;
        switch (event->type()) {
        case QEvent::MouseMove:
            mouseMoveEvent(&mouseEvent);
            break;
        case QEvent::MouseButtonPress:
            mousePressEvent(&mouseEvent);
            break;
        case QEvent::MouseButtonRelease:
            mouseReleaseEvent(&mouseEvent);
            break;
        default:
            break;
        }
        if (event->type() == QEvent::MouseButtonRelease
                && cancelBlockedSwipe(item, localPos))
            return true;
        return holdRelease;
    }
    stopHoldTimer("pointer left item");
    if (event->type() == QEvent::MouseButtonRelease) {
        m_pressed = false;
        setDownOverride(Down::Default);
    }
    return false;
}

GestureFilterArea::Down GestureFilterArea::downwardOwner(QQuickItem *pressed) const
{
    bool scrolls = false;
    for (QQuickItem *it = pressed; it && it != this; it = it->parentItem()) {
        if (!it->inherits("QQuickFlickable"))
            continue;
        scrolls = true;
        if (it->property("atYBeginning").toBool())
            continue;
        // Snapping can settle a fraction of a pixel short of the start.
        // yPosition counts from the start whatever the margins or header.
        const auto *area = it->property("visibleArea").value<QObject *>();
        const qreal ratio = area ? area->property("heightRatio").toReal() : 0;
        if (ratio <= 0 || area->property("yPosition").toReal()
                              / ratio * it->height() > 1.0)
            return Down::Blocked;
    }
    return scrolls ? Down::Allowed : Down::Default;
}

void GestureFilterArea::setDownOverride(Down down)
{
    const bool before = toBottomAllowed();
    m_downOverride = down;
    if (toBottomAllowed() != before)
        emit toBottomAllowedChanged();
}

void GestureFilterArea::takeOverFromList()
{
    QPointer<QQuickItem> grabber = window() ? window()->mouseGrabberItem() : nullptr;
    grabMouse();
    // A list that loses the grab exactly at its start has nothing to animate
    // back, and Qt then leaves it "moving" for good.
    if (m_scrollAware && grabber && grabber->inherits("QQuickFlickable")) {
        QMetaObject::invokeMethod(grabber, "cancelFlick");
        QMetaObject::invokeMethod(grabber, "returnToBounds");
    }
}

// A swipe this area had no panel for ends on the button it started on, which
// would take the release as a tap and launch an app.
bool GestureFilterArea::cancelBlockedSwipe(QQuickItem *item, const QPointF &pos)
{
    if (!m_scrollAware || !item || item->keepMouseGrab()
            || !item->inherits("QQuickMouseArea"))
        return false;
    const QPointF moved = pos - m_startPos;
    if (qMax(qAbs(moved.x()), qAbs(moved.y())) < width() * 0.12)
        return false;
    if (window() && window()->mouseGrabberItem() == item)
        item->ungrabMouse();
    return true;
}

void GestureFilterArea::mouseUngrabEvent() {
    stopHoldTimer("ungrab");
    if (m_pressed && !m_tracing) {
        // Grab was stolen during an active panel swipe — still snap
        qreal currVel = m_horizontal ? m_velocityX : m_velocityY;
        emit swipeReleased(m_horizontal, currVel, false);
    }
    m_pressed = false;
}

void GestureFilterArea::setPressAndHoldEnabled(bool enabled)
{
    if (m_pressAndHoldEnabled == enabled)
        return;
    m_pressAndHoldEnabled = enabled;
    if (!enabled)
        stopHoldTimer("hold disabled");
    emit pressAndHoldEnabledChanged();
}

void GestureFilterArea::setPressAndHoldInterval(int interval)
{
    interval = qMax(1, interval);
    if (m_pressAndHoldInterval == interval)
        return;
    m_pressAndHoldInterval = interval;
    emit pressAndHoldIntervalChanged();
}

void GestureFilterArea::setScrollAware(bool aware)
{
    if (m_scrollAware == aware)
        return;
    m_scrollAware = aware;
    setDownOverride(Down::Default);
    emit scrollAwareChanged();
}

void GestureFilterArea::setTopEdge(qreal height)
{
    if (qFuzzyCompare(m_topEdge + 1, height + 1))
        return;
    m_topEdge = height;
    emit topEdgeChanged();
}
