import QtQuick
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.modules.launcher.services

// Fork addition: one row of the launcher's >clipboard mode
Item {
    id: root

    required property var modelData
    required property var list

    function onClicked(): void {
        if (Clipboard.deleteMode) {
            onDeleteRequested();
            return;
        }
        Clipboard.copy(root.modelData);
        root.list.screenState.launcher = false;
    }

    function onDeleteRequested(): void {
        Clipboard.remove(root.modelData);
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

        // Image entries show a thumbnail once it has been decoded to the cache
        Item {
            id: thumb

            readonly property bool isImage: root.modelData?.image ?? false
            readonly property string path: {
                Clipboard.imageRevision; // re-evaluate when decoding finishes
                return Clipboard.imagePath(root.modelData);
            }

            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: isImage ? Tokens.sizes.launcher.itemHeight - Tokens.padding.small * 2 : iconSizer.implicitWidth
            implicitHeight: isImage ? implicitWidth : iconSizer.implicitHeight
            width: implicitWidth
            height: implicitHeight

            Rectangle {
                anchors.fill: parent
                visible: thumb.isImage
                radius: Tokens.rounding.small
                color: Colours.palette.surfaceContainerHigh
            }

            Image {
                id: img

                anchors.fill: parent
                anchors.margins: 2
                visible: thumb.isImage && status === Image.Ready
                source: thumb.isImage && thumb.path ? `file://${thumb.path}` : ""
                sourceSize.width: width * 2
                sourceSize.height: height * 2
                fillMode: Image.PreserveAspectFit
                asynchronous: true // plain file, not an icon-theme lookup
                cache: false
            }

            MaterialIcon {
                id: icon

                anchors.centerIn: parent
                visible: !thumb.isImage || img.status !== Image.Ready
                text: root.modelData?.image ? "image" : "content_paste"
                color: Clipboard.deleteMode ? Colours.palette.error : Colours.palette.onSurfaceVariant
                fontStyle: Tokens.font.icon.builders.large.scale(1.3).build()
            }
        }

        MaterialIcon {
            id: iconSizer

            visible: false
            text: "content_paste"
            fontStyle: Tokens.font.icon.builders.large.scale(1.3).build()
        }

        Column {
            anchors.left: thumb.right
            anchors.leftMargin: Tokens.spacing.medium
            anchors.right: action.left
            anchors.rightMargin: Tokens.spacing.medium
            anchors.verticalCenter: parent.verticalCenter

            StyledText {
                anchors.left: parent.left
                anchors.right: parent.right

                text: root.modelData?.image ? Tr.tr("Image · %1 × %2 · %3").arg(root.modelData.width).arg(root.modelData.height).arg(root.modelData.format.toUpperCase()) : (root.modelData?.preview ?? "")
                font: Tokens.font.body.medium
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            StyledText {
                anchors.left: parent.left
                anchors.right: parent.right

                text: Clipboard.deleteMode ? Tr.tr("Enter to delete") : Tr.tr("#%1 · %2Shift+Delete to remove").arg(root.modelData?.id ?? "").arg(root.modelData?.image ? root.modelData.size + " · " : "")
                font: Tokens.font.body.small
                color: Colours.palette.outline
                elide: Text.ElideRight
            }
        }

        MaterialIcon {
            id: action

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: Clipboard.deleteMode ? "delete" : ""
            color: Colours.palette.error
            fontStyle: Tokens.font.icon.large
        }
    }
}
