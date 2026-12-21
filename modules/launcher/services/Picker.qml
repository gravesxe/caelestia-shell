pragma Singleton

import QtQuick
import Quickshell

// Fork addition: hands a requested search text (e.g. ">emoji ") from the picker
// IPC handler to the launcher on the right screen, whether or not that
// launcher's content has been created yet.
Singleton {
    id: root

    property var pendingScreen: null
    property string pendingText

    signal requested(var screenState, string text)

    function request(screenState: var, text: string): void {
        pendingScreen = screenState;
        pendingText = text;
        requested(screenState, text);
    }

    function take(screenState: var): string {
        if (pendingScreen !== screenState)
            return "";
        pendingScreen = null;
        return pendingText;
    }
}
