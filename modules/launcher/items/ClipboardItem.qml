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

        MaterialIcon {
            id: icon

            anchors.verticalCenter: parent.verticalCenter
            text: root.modelData?.image ? "image" : "content_paste"
            color: Clipboard.deleteMode ? Colours.palette.error : Colours.palette.onSurfaceVariant
            fontStyle: Tokens.font.icon.builders.large.scale(1.3).build()
        }

        Column {
            anchors.left: icon.right
            anchors.leftMargin: Tokens.spacing.medium
            anchors.right: action.left
            anchors.rightMargin: Tokens.spacing.medium
            anchors.verticalCenter: parent.verticalCenter

            StyledText {
                anchors.left: parent.left
                anchors.right: parent.right

                text: root.modelData?.preview ?? ""
                font: Tokens.font.body.medium
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            StyledText {
                anchors.left: parent.left
                anchors.right: parent.right

                text: Clipboard.deleteMode ? Tr.tr("Enter to delete") : Tr.tr("#%1 · Shift+Delete to remove").arg(root.modelData?.id ?? "")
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
