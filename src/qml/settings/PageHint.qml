import QtQuick 2.9
import org.asteroid.controls 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0

// A centred line above or below the rows of a settings page.
AdaptiveLabel {
    width: parent.width
    topPadding: Dims.h(2)
    horizontalAlignment: Text.AlignHCenter
    wrapMode: Text.WordWrap
    color: Theme.textSecondary
    font.pixelSize: UiScale.textPx(Dims.l(5))
    font.family: Theme.fontFamily
}
