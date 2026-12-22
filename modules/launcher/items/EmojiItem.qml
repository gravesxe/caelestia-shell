import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Scheme
import qs.components

// Fork addition: one row of the launcher's >emoji mode
Item {
    id: root

    required property var modelData
    required property var list

    readonly property bool emoticon: modelData?.emoticon ?? false

    function onClicked(): void {
        Quickshell.execDetached(["wl-copy", "--", root.modelData.output]);
        root.list.screenState.launcher = false;
    }

    implicitHeight: Tokens.sizes.launcher.itemHeight

    anchors.left: parent?.left
    anchors.right: parent?.right

    StateLayer {
        radius: Tokens.rounding.large
        onClicked: root.onClicked()
    }

    Item {
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.medium
        anchors.rightMargin: Tokens.padding.medium
        anchors.margins: Tokens.padding.small

        StyledRect {
            id: glyphBox

            visible: !root.emoticon
            anchors.verticalCenter: parent.verticalCenter

            implicitWidth: parent.height * 0.95
            implicitHeight: parent.height * 0.95
            radius: Tokens.rounding.medium
            color: Colours.tPalette.surfaceContainerHigh

            StyledText {
                id: glyph

                anchors.fill: parent
                anchors.margins: Tokens.padding.small
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter

                // Shrink the font, not the item: scaled NativeRendering text looks pixelated.
                // Not Text.Fit: it tries many sizes, and each new size costs a slow font
                // fallback lookup on the GUI thread. Use one of a few fixed steps instead.
                readonly property real fit: width <= 0 || height <= 0 ? 1 : Math.min(1, width / Math.max(1, metrics.advanceWidth, metrics.tightBoundingRect.width), height / Math.max(1, metrics.tightBoundingRect.height))

                text: metrics.text
                // U+FDFD is so wide in the default fallback font that NativeRendering draws
                // nothing; the Nastaliq design is compact enough to draw and read
                font.family: text === "\uFDFD" ? "Noto Nastaliq Urdu" : Tokens.font.body.small.family
                font.pointSize: metrics.font.pointSize * Math.pow(2, Math.floor(Math.log2(fit) * 4) / 4)

                TextMetrics {
                    id: metrics

                    text: root.modelData?.glyph ?? ""
                    font.family: glyph.font.family
                    font.pointSize: Tokens.font.title.large.pointSize
                }
            }
        }

        Column {
            anchors.left: root.emoticon ? parent.left : glyphBox.right
            anchors.leftMargin: root.emoticon ? 0 : Tokens.spacing.medium
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            StyledText {
                anchors.left: parent.left
                anchors.right: parent.right

                text: root.emoticon ? root.modelData?.glyph ?? "" : root.modelData?.desc ?? ""
                font: root.emoticon ? Tokens.font.body.large : Tokens.font.body.medium
                elide: Text.ElideRight
            }

            StyledText {
                anchors.left: parent.left
                anchors.right: parent.right

                text: root.emoticon ? root.modelData?.desc ?? "" : root.modelData?.codepoints ?? ""
                font: Tokens.font.body.small
                color: Colours.palette.outline
                elide: Text.ElideRight
            }
        }
    }
}
