#pragma once

#include <qobject.h>
#include <qqmlintegration.h>
#include <qstringlist.h>
#include <qvariant.h>

#include <memory>
#include <string_view>
#include <vector>

class QProcess;

namespace caelestia::shell::models {

// Fork addition: in-memory index of `caelestia emoji list` (emoji, emoticons,
// every Unicode character) for the launcher's >emoji mode. Loaded once in the
// background; searched in C++ because the list is ~184k lines.
class EmojiIndex : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(bool loaded READ loaded NOTIFY loadedChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    Q_PROPERTY(int count READ count NOTIFY loadedChanged)
    Q_PROPERTY(QStringList command READ command WRITE setCommand NOTIFY commandChanged)

public:
    struct Entry {
        QString glyph;      // what the row shows
        QString output;     // what gets copied
        QString desc;       // search words as shown
        QString codepoints; // "U+1F600 U+FE0F"
        bool emoticon = false;
    };

    // A line of the list, as positions in Index::text
    struct Line {
        quint32 start;
        quint32 size;
        quint32 hayStart; // lowercase "glyph desc" for searching
        quint32 haySize;
    };

    // The list is kept as text and only parsed for the rows shown: an Entry per line takes ~8x the memory.
    // The searchable form is the line itself for most lines, the others are appended to the text.
    struct Index {
        QByteArray text;
        std::vector<Line> lines;

        [[nodiscard]] QString line(size_t i) const;
        [[nodiscard]] std::string_view haystack(size_t i) const;
    };

    explicit EmojiIndex(QObject* parent = nullptr);
    ~EmojiIndex() override;

    [[nodiscard]] bool loaded() const;
    [[nodiscard]] bool loading() const;
    [[nodiscard]] int count() const;

    [[nodiscard]] QStringList command() const;
    void setCommand(const QStringList& command);

    // Starts loading if not loaded yet. Safe to call repeatedly.
    Q_INVOKABLE void load();
    Q_INVOKABLE void reload();

    // Up to `limit` best matches as {glyph, output, desc, emoticon} maps.
    Q_INVOKABLE [[nodiscard]] QVariantList search(const QString& query, int limit = 200) const;

    // Parses one line of `caelestia emoji list` output. Public for tests.
    [[nodiscard]] static bool parseLine(const QString& line, Entry& entry);

signals:
    void loadedChanged();
    void loadingChanged();
    void commandChanged();

private:
    QStringList m_command;
    std::shared_ptr<const Index> m_index;
    QProcess* m_proc = nullptr;
    bool m_loading = false;
    bool m_reloadQueued = false;

    void finishLoad(const QByteArray& output);
};

} // namespace caelestia::shell::models
