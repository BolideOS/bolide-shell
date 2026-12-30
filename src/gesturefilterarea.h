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

#ifndef GESTUREFILTERAREA_H
#define GESTUREFILTERAREA_H

#include <QElapsedTimer>
#include <QObject>
#include <QQuickItem>
#include <QTimer>

class GestureFilterArea : public QQuickItem
{
    Q_OBJECT

    Q_PROPERTY(bool toRightAllowed WRITE setToRightAllowed READ toRightAllowed NOTIFY toRightAllowedChanged)
    Q_PROPERTY(bool toLeftAllowed WRITE setToLeftAllowed READ toLeftAllowed NOTIFY toLeftAllowedChanged)
    Q_PROPERTY(bool toBottomAllowed WRITE setToBottomAllowed READ toBottomAllowed NOTIFY toBottomAllowedChanged)
    Q_PROPERTY(bool toTopAllowed WRITE setToTopAllowed READ toTopAllowed NOTIFY toTopAllowedChanged)
    Q_PROPERTY(bool pressAndHoldEnabled READ pressAndHoldEnabled
               WRITE setPressAndHoldEnabled NOTIFY pressAndHoldEnabledChanged)
    Q_PROPERTY(int pressAndHoldInterval
               READ pressAndHoldInterval
               WRITE setPressAndHoldInterval
               NOTIFY pressAndHoldIntervalChanged)
    // For a panel with scrolling content: a downward swipe belongs to this
    // area when the pressed content is scrolled to its start, or when the
    // swipe starts within topEdge of the top. A blocked swipe is not a tap.
    Q_PROPERTY(bool scrollAware READ scrollAware WRITE setScrollAware NOTIFY scrollAwareChanged)
    Q_PROPERTY(qreal topEdge READ topEdge WRITE setTopEdge NOTIFY topEdgeChanged)

public:
    GestureFilterArea(QQuickItem *parent = 0);
    bool toRightAllowed()  { return m_toRightAllowed;  }
    bool toLeftAllowed()   { return m_toLeftAllowed;   }
    bool toBottomAllowed() {
        return m_downOverride == Down::Default ? m_toBottomAllowed
                                               : m_downOverride == Down::Allowed;
    }
    bool toTopAllowed()    { return m_toTopAllowed;    }
    bool pressAndHoldEnabled() const { return m_pressAndHoldEnabled; }
    int pressAndHoldInterval() const { return m_pressAndHoldInterval; }
    bool scrollAware() const { return m_scrollAware; }
    qreal topEdge() const { return m_topEdge; }

    void setToRightAllowed(const bool allowed) {
        if (m_toRightAllowed != allowed) {
            m_toRightAllowed = allowed;
            emit toRightAllowedChanged();
        }
    }
    void setToLeftAllowed(const bool allowed) {
        if (m_toLeftAllowed != allowed) {
            m_toLeftAllowed = allowed;
            emit toLeftAllowedChanged();
        }
    }
    void setToBottomAllowed(const bool allowed) {
        const bool before = toBottomAllowed();
        m_toBottomAllowed = allowed;
        if (toBottomAllowed() != before)
            emit toBottomAllowedChanged();
    }
    void setToTopAllowed(const bool allowed) {
        if (m_toTopAllowed != allowed) {
            m_toTopAllowed = allowed;
            emit toTopAllowedChanged();
        }
    }
    void setPressAndHoldEnabled(bool enabled);
    void setPressAndHoldInterval(int interval);
    void setScrollAware(bool aware);
    void setTopEdge(qreal height);

signals:
    // Any finger-down inside the area, before children or gestures act on it.
    void touchPressed();
    void swipeMoved(bool horizontal, qreal delta);
    void swipeReleased(bool horizontal, qreal velocity, bool tracing);
    void pressAndHold(qreal x, qreal y);

    void toRightAllowedChanged();
    void toLeftAllowedChanged();
    void toTopAllowedChanged();
    void toBottomAllowedChanged();
    void pressAndHoldEnabledChanged();
    void pressAndHoldIntervalChanged();
    void scrollAwareChanged();
    void topEdgeChanged();

private:
    enum class Down { Default, Allowed, Blocked };

    bool m_toRightAllowed, m_toLeftAllowed, m_toBottomAllowed, m_toTopAllowed;

    bool m_horizontal = false;
    bool m_pressed = false;
    bool m_tracing = false;
    bool m_pressAndHoldEnabled = true;
    bool m_holdEmitted = false;
    unsigned int m_counter = 0;
    QPointF m_prevPos;
    QPointF m_startPos;
    ulong m_prevTimestamp = 0;
    qreal m_velocityX = 0;
    qreal m_velocityY = 0;
    qreal m_threshold = 0;
    int m_pressAndHoldInterval = 650;
    QTimer *m_pressAndHoldTimer = nullptr;
    QElapsedTimer m_pressClock;
    qreal m_maxDrift = 0;
    bool m_scrollAware = false;
    qreal m_topEdge = 0;
    Down m_downOverride = Down::Default;

    void stopHoldTimer(const char *why);
    void setDownOverride(Down down);
    Down downwardOwner(QQuickItem *pressed) const;
    void takeOverFromList();
    bool cancelBlockedSwipe(QQuickItem *item, const QPointF &pos);

protected:
    virtual bool childMouseEventFilter(QQuickItem *, QEvent *);
    virtual void mousePressEvent(QMouseEvent *event);
    virtual void mouseMoveEvent(QMouseEvent *event);
    virtual void mouseReleaseEvent(QMouseEvent *event);
    virtual void mouseUngrabEvent();
    virtual void geometryChanged(const QRectF &newGeometry, const QRectF &oldGeometry);
    bool filterMouseEvent(QQuickItem *item, QMouseEvent *event);
};

#endif // GESTUREFILTERAREA_H
