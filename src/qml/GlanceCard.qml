/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * GlanceCard.qml: one glance card of the glance list, Garmin style:
 *
 *   | accent  [icon] Name
 *   | bar     graph line (GlanceBar)            (optional)
 *   | bar     value left ............ value right (or a spark graph)
 *   | bar     [icon] 2 h ago   [icon] 6h 30m   (optional, dual-icon/counts)
 *
 * It draws the plain model GlanceData.cardModel() builds and reads every
 * size, font and colour from GlanceStyle; no layout value lives here. Text
 * wraps (also inside a long word) instead of clipping, so a larger UiScale
 * text size grows the card: `preferredHeight` is the height the content needs
 * and the list never makes a card shorter than that. All foreground colours
 * are opaque.
 *
 * Tap emits activated(), press-and-hold emits longPressed() (the list opens
 * Settings -> Glances). No timers, no animations.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.bolide.glances 1.0

MouseArea {
    id: card

    // The model of GlanceData.cardModel().
    property var glance: null
    // Keeps the content clear of the round screen's corners.
    property real safeInset: 0
    // The card at the middle of the list: a wider white bar over an accent tint.
    property bool selected: false

    readonly property var info: glance || ({})
    readonly property real contentLeft:
        safeInset + GlanceStyle.accentBarWidthSelected + GlanceStyle.accentBarGap
    readonly property real contentWidth:
        Math.max(0, width - contentLeft - safeInset)
    readonly property real preferredHeight:
        Math.ceil(content.implicitHeight + 2 * GlanceStyle.cardPadding)
    readonly property color accentColor: GlanceStyle.resolve(info.accent)
    readonly property bool hasText:
        !!info.textLeft || !!info.textRight
    readonly property bool hasItems:
        !!info.items && info.items.length > 0

    signal activated()
    signal longPressed()

    onClicked: card.activated()
    onPressAndHold: card.longPressed()

    Rectangle {
        anchors.fill: parent
        color: card.pressed ? GlanceStyle.pressed : "transparent"
    }

    Rectangle {
        objectName: "glanceCardTint"
        anchors.fill: parent
        visible: card.selected && !card.pressed
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: GlanceStyle.selectedTint(card.accentColor, true)
            }
            GradientStop {
                position: 1
                color: GlanceStyle.selectedTint(card.accentColor, false)
            }
        }
    }

    Rectangle {
        objectName: "glanceCardAccent"
        x: card.safeInset
        y: GlanceStyle.cardPadding
        width: card.selected ? GlanceStyle.accentBarWidthSelected
                             : GlanceStyle.accentBarWidth
        height: Math.max(0, card.height - 2 * GlanceStyle.cardPadding)
        radius: width / 2
        color: card.selected ? GlanceStyle.selectedBar : card.accentColor
    }

    Column {
        id: content
        objectName: "glanceCardContent"
        x: card.contentLeft
        y: Math.max(GlanceStyle.cardPadding, (card.height - height) / 2)
        width: card.contentWidth
        spacing: GlanceStyle.lineSpacing

        // Line 1: icon + name.
        Item {
            width: content.width
            height: Math.max(nameIcon.visible ? nameIcon.height : 0,
                             nameLabel.height)

            Icon {
                id: nameIcon
                objectName: "glanceCardIcon"
                visible: !!card.info.icon
                anchors.verticalCenter: parent.verticalCenter
                width: GlanceStyle.iconSize
                height: GlanceStyle.iconSize
                name: card.info.icon || ""
                color: card.accentColor
            }

            Label {
                id: nameLabel
                objectName: "glanceCardName"
                anchors.left: nameIcon.visible ? nameIcon.right : parent.left
                anchors.leftMargin: nameIcon.visible ? GlanceStyle.iconMargin : 0
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - (nameIcon.visible
                    ? nameIcon.width + GlanceStyle.iconMargin : 0)
                text: card.info.title || ""
                font: GlanceStyle.nameFont
                color: GlanceStyle.textPrimary
                wrapMode: Text.Wrap
            }
        }

        // Line 2: the graph.
        GlanceBar {
            objectName: "glanceCardBar"
            visible: !!card.info.bar
            width: content.width
            height: visible ? implicitHeight : 0
            spec: card.info.bar || null
        }

        // Line 3 (or line 2 of the two-line cards): value left, value right.
        Item {
            id: textLine
            objectName: "glanceCardText"
            visible: card.hasText
            width: content.width
            height: visible ? Math.max(leftLabel.height, rightLabel.height,
                                       spark.visible ? spark.height : 0) : 0

            Label {
                id: leftLabel
                objectName: "glanceCardLeft"
                anchors.left: parent.left
                anchors.right: spark.visible ? spark.left
                               : rightLabel.visible ? rightLabel.left
                                                    : parent.right
                anchors.rightMargin: spark.visible || rightLabel.visible
                                     ? GlanceStyle.itemSpacing : 0
                text: card.info.textLeft || ""
                font: GlanceStyle.valueFont
                color: card.info.noData
                       ? GlanceStyle.textNoData : GlanceStyle.textPrimary
                wrapMode: Text.Wrap
            }

            // The history graph of a spark glance (heart rate), where the
            // right value would be.
            GlanceSpark {
                id: spark
                objectName: "glanceCardSpark"
                visible: !!card.info.spark
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * GlanceStyle.sparkWidthShare
                spec: card.info.spark || null
                color: card.accentColor
            }

            Label {
                id: rightLabel
                objectName: "glanceCardRight"
                visible: !!card.info.textRight
                anchors.right: parent.right
                width: Math.min(implicitWidth, parent.width * 0.6)
                horizontalAlignment: Text.AlignRight
                text: card.info.textRight || ""
                font: GlanceStyle.valueRightFont
                color: GlanceStyle.textSecondary
                wrapMode: Text.Wrap
            }
        }

        // Line 2 of dual-icon / counts: small icons, each with its value.
        Flow {
            objectName: "glanceCardItems"
            visible: card.hasItems
            width: content.width
            spacing: GlanceStyle.itemSpacing

            Repeater {
                model: card.info.items || []

                Row {
                    spacing: GlanceStyle.iconMargin

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: GlanceStyle.iconSize
                        height: GlanceStyle.iconSize
                        name: modelData.icon || ""
                        color: card.accentColor
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, Math.max(
                            0, content.width - GlanceStyle.iconSize
                               - GlanceStyle.iconMargin))
                        text: modelData.text || ""
                        font: GlanceStyle.valueFont
                        color: GlanceStyle.textPrimary
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }

    Rectangle {
        anchors.bottom: parent.bottom
        x: card.contentLeft
        width: card.contentWidth
        height: GlanceStyle.separatorHeight
        color: GlanceStyle.separator
    }
}
