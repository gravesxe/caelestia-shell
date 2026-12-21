pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Fork addition: cliphist history for the launcher's >clipboard mode
// (replaces the CLI's fuzzel-based clipboard pick/delete).
Singleton {
    id: root

    property list<var> entries: []
    property bool deleteMode: false
    readonly property bool loading: listProc.running

    function refresh(): void {
        listProc.running = false;
        listProc.running = true;
    }

    function query(search: string): var {
        const terms = search.trim().toLowerCase().split(/\s+/).filter(t => t);
        if (terms.length === 0)
            return [...entries];
        return entries.filter(e => terms.every(t => e.lower.includes(t)));
    }

    function copy(entry: var): void {
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" | cliphist decode | wl-copy', "sh", entry.line]);
    }

    function remove(entry: var): void {
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" | cliphist delete', "sh", entry.line]);
        entries = entries.filter(e => e.id !== entry.id);
    }

    function parse(text: string): void {
        const list = [];
        for (const line of text.split("\n")) {
            const tab = line.indexOf("\t");
            if (tab <= 0)
                continue;
            const preview = line.slice(tab + 1);
            const image = /^\[\[ binary data .* \]\]$/.test(preview);
            list.push({
                id: line.slice(0, tab),
                line,
                preview,
                image,
                lower: preview.toLowerCase()
            });
        }
        entries = list;
    }

    Process {
        id: listProc

        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: root.parse(text)
        }
    }
}
