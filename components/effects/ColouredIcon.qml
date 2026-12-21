pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets
import Caelestia.Multimedia

IconImage {
    id: root

    required property color colour

    asynchronous: false // Fork: icon loads off the GUI thread race Qt's icon loader and crash

    layer.enabled: true
    layer.effect: Colouriser {
        sourceColor: analyser.dominantColour
        colorizationColor: root.colour

        VisualAnalyser {
            id: analyser

            source: root.source
        }
    }
}
