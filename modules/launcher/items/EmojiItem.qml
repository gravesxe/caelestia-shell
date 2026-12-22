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

                // Shrink the font, not the item: scaled NativeRendering text looks pixelated
                fontSizeMode: Text.Fit
                minimumPointSize: 1

                text: root.modelData?.glyph ?? ""
                font.pointSize: Tokens.font.title.large.pointSize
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
