pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

// Fork addition: cliphist history for the launcher's >clipboard mode
// (replaces the CLI's fuzzel-based clipboard pick/delete).
Singleton {
    id: root

    property list<var> entries: []
    property bool deleteMode: false
    readonly property bool loading: listProc.running
    readonly property string imageDir: `${Paths.cache}/clipboard`
    // Bumped when thumbnails finish decoding so items reload their images
    property int imageRevision: 0
    // Entry ids whose thumbnail exists in imageDir
    property var decoded: ({})

    function imagePath(entry: var): string {
        return entry?.image && decoded[entry.id] ? `${imageDir}/${entry.id}.${entry.format}` : "";
    }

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
            const m = /^\[\[ binary data (.+?) (\w+) (\d+)x(\d+) \]\]$/.exec(preview);
            const image = m !== null;
            list.push({
                id: line.slice(0, tab),
                line,
                preview,
                image,
                size: m ? m[1] : "",
                format: m ? m[2].toLowerCase() : "",
                width: m ? parseInt(m[3]) : 0,
                height: m ? parseInt(m[4]) : 0,
                lower: preview.toLowerCase()
            });
        }
        entries = list;
        decodeImages(list.filter(e => e.image).slice(0, 60));
    }

    // Decode image entries to the cache so the launcher can preview them. Existing files are kept;
    // files for entries no longer in the history are removed.
    function decodeImages(images: var): void {
        const script = 'dir=$1; shift; mkdir -p "$dir"; keep=""; ' + 'for e in "$@"; do id=${e%%:*}; f="$dir/${e#*:}"; keep="$keep $f"; ' + '[ -s "$f" ] || { printf "%s\\t\\n" "$id" | cliphist decode > "$f.tmp" 2>/dev/null && mv "$f.tmp" "$f" || rm -f "$f.tmp"; }; done; ' + 'for f in "$dir"/*; do [ -e "$f" ] || continue; case " $keep " in *" $f "*) basename "$f";; *) rm -f "$f";; esac; done';
        decodeProc.command = ["sh", "-c", script, "sh", imageDir, ...images.map(e => `${e.id}:${e.id}.${e.format}`)];
        decodeProc.running = false;
        decodeProc.running = true;
    }

    Process {
        id: listProc

        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: root.parse(text)
        }
    }

    Process {
        id: decodeProc

        stdout: StdioCollector {
            onStreamFinished: {
                const d = {};
                for (const f of text.split("\n"))
                    if (f)
                        d[f.split(".")[0]] = true;
                root.decoded = d;
                root.imageRevision++;
            }
        }
    }
}
