#include "emojiindex.hpp"

#include <qelapsedtimer.h>
#include <qfuturewatcher.h>
#include <qloggingcategory.h>
#include <qprocess.h>
#include <qregularexpression.h>
#include <qtconcurrentmap.h>
#include <qtconcurrentrun.h>

#include <algorithm>
#include <cctype>
#include <string_view>

Q_LOGGING_CATEGORY(lcEmojiIndex, "caelestia.models.emojiindex", QtInfoMsg)

namespace caelestia::shell::models {

using Qt::StringLiterals::operator""_s;

namespace {

struct Match {
    int score;
    int index;
};

constexpr int k_chunkSize = 16384;

// Word boundary: end of string, or an ASCII character that isn't a letter/digit
// (space, ';', ',', '(', '-', ...). Bytes of multi-byte UTF-8 never count.
bool isBoundary(std::string_view hay, size_t pos) {
    if (pos >= hay.size())
        return true;
    const auto c = static_cast<unsigned char>(hay[pos]);
    return c < 0x80 && !std::isalnum(c);
}

// 0 = no match, 1 = substring, 2 = word prefix, 3 = whole word
int termScore(std::string_view hay, std::string_view term) {
    int best = 0;
    size_t pos = hay.find(term);
    while (pos != std::string_view::npos) {
        const bool start = pos == 0 || isBoundary(hay, pos - 1);
        const int score = start ? (isBoundary(hay, pos + term.size()) ? 3 : 2) : 1;
        best = std::max(best, score);
        if (best == 3)
            break;
        pos = hay.find(term, pos + 1);
    }
    return best;
}

QString decodeToken(const QString& token) {
    // Whitespace/control characters are listed as "U+XXXX" by the CLI fork
    if (!token.startsWith(u"U+"))
        return token;

    bool ok = false;
    const auto cp = token.mid(2).toUInt(&ok, 16);
    if (!ok || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF))
        return token;

    const char32_t ch = cp;
    return QString::fromUcs4(&ch, 1);
}

// Splits a line into its glyph and words. Returns whether they are separated by two spaces, which
// emoticons (and Nerd Font glyphs) use; everything else uses the first space.
bool splitLine(const QString& line, QString& token, QString& desc) {
    auto sep = line.indexOf(u"  "_s);
    const bool twoSpaces = sep > 0;
    if (sep <= 0)
        sep = line.indexOf(u' ');

    token = sep > 0 ? line.left(sep) : line;
    desc = sep > 0 ? line.mid(sep).trimmed() : QString();
    return twoSpaces;
}

EmojiIndex::Index buildIndex(const QByteArray& output) {
    EmojiIndex::Index index;
    index.lines.reserve(static_cast<size_t>(output.count('\n')) + 1);

    QByteArray extra;
    QString token;
    QString desc;

    qsizetype start = 0;
    while (start < output.size()) {
        auto end = output.indexOf('\n', start);
        if (end < 0)
            end = output.size();

        const auto raw = QByteArrayView(output).sliced(start, end - start);
        const auto line = QString::fromUtf8(raw).trimmed();
        if (!line.isEmpty()) {
            splitLine(line, token, desc);
            const auto hay = (token.toLower() + u' ' + desc.toLower()).toUtf8();

            EmojiIndex::Line entry{ static_cast<quint32>(start), static_cast<quint32>(raw.size()),
                static_cast<quint32>(start), static_cast<quint32>(raw.size()) };
            if (hay != raw) {
                entry.hayStart = static_cast<quint32>(output.size() + extra.size());
                entry.haySize = static_cast<quint32>(hay.size());
                extra += hay;
            }
            index.lines.push_back(entry);
        }

        start = end + 1;
    }

    index.text.reserve(output.size() + extra.size());
    index.text += output;
    index.text += extra;
    index.lines.shrink_to_fit();
    return index;
}

} // namespace

QString EmojiIndex::Index::line(size_t i) const {
    const auto& l = lines[i];
    return QString::fromUtf8(text.constData() + l.start, l.size);
}

std::string_view EmojiIndex::Index::haystack(size_t i) const {
    const auto& l = lines[i];
    return { text.constData() + l.hayStart, l.haySize };
}

EmojiIndex::EmojiIndex(QObject* parent)
    : QObject(parent)
    , m_command({ u"caelestia"_s, u"emoji"_s, u"list"_s }) {}

EmojiIndex::~EmojiIndex() {
    if (m_proc) {
        m_proc->kill();
        m_proc->waitForFinished(1000);
    }
}

bool EmojiIndex::loaded() const {
    return m_index != nullptr;
}

bool EmojiIndex::loading() const {
    return m_loading;
}

int EmojiIndex::count() const {
    return m_index ? static_cast<int>(m_index->lines.size()) : 0;
}

QStringList EmojiIndex::command() const {
    return m_command;
}

void EmojiIndex::setCommand(const QStringList& command) {
    if (m_command == command)
        return;
    m_command = command;
    emit commandChanged();
    if (m_index)
        reload();
}

bool EmojiIndex::parseLine(const QString& rawLine, Entry& entry) {
    const auto line = rawLine.trimmed();
    if (line.isEmpty())
        return false;

    QString token;
    entry.emoticon = splitLine(line, token, entry.desc);
    entry.output = decodeToken(token);
    entry.glyph = token;

    // Nerd Font lines also have two spaces but are single glyphs, not emoticons
    if (entry.emoticon && entry.output.size() <= 2 && entry.desc.startsWith(u"nf-"))
        entry.emoticon = false;

    // The CLI fork appends " u+xxxx" for searching; no need to show it twice
    static const QRegularExpression trailingCp(u" u\\+[0-9a-f]{4,6}$"_s);
    entry.desc.remove(trailingCp);

    // Han lines start with "cjk unified ideograph-4e00 han chinese kanji hanzi";
    // show the meaning and readings instead (the codepoint is shown separately)
    static const QRegularExpression hanPrefix(
        u"^cjk (unified|compatibility) ideograph-[0-9a-f]+ han chinese kanji hanzi ?"_s);
    if (entry.desc.contains(hanPrefix)) {
        entry.desc.remove(hanPrefix);
        if (entry.desc.isEmpty())
            entry.desc = u"cjk ideograph"_s;
    }

    if (!entry.emoticon) {
        QStringList cps;
        for (const auto cp : entry.output.toUcs4())
            cps << u"U+%1"_s.arg(cp, 4, 16, QLatin1Char('0')).toUpper();
        entry.codepoints = cps.join(u' ');
    }
    return true;
}

void EmojiIndex::load() {
    if (m_index || m_loading)
        return;

    if (m_command.isEmpty()) {
        qCWarning(lcEmojiIndex) << "No command set, cannot load emoji list";
        return;
    }

    m_loading = true;
    emit loadingChanged();

    m_proc = new QProcess(this);
    m_proc->setProcessChannelMode(QProcess::SeparateChannels);

    connect(m_proc, &QProcess::finished, this, [this](int exitCode, QProcess::ExitStatus status) {
        const auto output = m_proc->readAllStandardOutput();
        if (status != QProcess::NormalExit || exitCode != 0)
            qCWarning(lcEmojiIndex) << "Emoji list command failed:" << m_command << exitCode
                                    << m_proc->readAllStandardError().trimmed();
        m_proc->deleteLater();
        m_proc = nullptr;
        finishLoad(output);
    });

    connect(m_proc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        qCWarning(lcEmojiIndex) << "Failed to start emoji list command:" << m_command;
        m_proc->deleteLater();
        m_proc = nullptr;
        m_loading = false;
        emit loadingChanged();
    });

    m_proc->start(m_command.first(), m_command.mid(1), QIODevice::ReadOnly);
}

void EmojiIndex::reload() {
    if (m_loading) {
        m_reloadQueued = true;
        return;
    }
    m_index.reset();
    emit loadedChanged();
    load();
}

void EmojiIndex::finishLoad(const QByteArray& output) {
    auto* watcher = new QFutureWatcher<Index>(this);
    connect(watcher, &QFutureWatcher<Index>::finished, this, [this, watcher]() {
        m_index = std::make_shared<const Index>(watcher->future().takeResult());
        watcher->deleteLater();

        qCInfo(lcEmojiIndex) << "Loaded" << m_index->lines.size() << "entries";

        m_loading = false;
        emit loadingChanged();
        emit loadedChanged();

        if (m_reloadQueued) {
            m_reloadQueued = false;
            reload();
        }
    });
    watcher->setFuture(QtConcurrent::run(buildIndex, output));
}

QVariantList EmojiIndex::search(const QString& query, int limit) const {
    QVariantList results;
    if (!m_index || limit <= 0)
        return results;

    QElapsedTimer timer;
    timer.start();

    const auto& index = *m_index;
    const auto count = index.lines.size();
    const auto simplified = query.simplified();

    std::vector<Match> matches;
    if (simplified.isEmpty()) {
        const auto n = std::min<size_t>(static_cast<size_t>(limit), count);
        for (size_t i = 0; i < n; ++i)
            matches.push_back({ 0, static_cast<int>(i) });
    } else {
        const auto lowered = simplified.toLower();
        const auto whole = lowered.toStdString();

        std::vector<std::string> terms;
        for (const auto& t : lowered.split(u' ', Qt::SkipEmptyParts))
            terms.push_back(t.toStdString());

        // Search chunks in parallel; each returns its own matches
        std::vector<std::pair<size_t, size_t>> chunks;
        for (size_t s = 0; s < count; s += k_chunkSize)
            chunks.emplace_back(s, std::min(count, s + k_chunkSize));

        const auto perChunk = QtConcurrent::blockingMapped<std::vector<std::vector<Match>>>(
            chunks, [&index, &terms, &whole](const std::pair<size_t, size_t>& range) {
                std::vector<Match> out;
                for (size_t i = range.first; i < range.second; ++i) {
                    const auto hay = index.haystack(i);
                    int total = 0;
                    bool all = true;
                    for (const auto& term : terms) {
                        const int s = termScore(hay, term);
                        if (s == 0) {
                            all = false;
                            break;
                        }
                        total += s;
                    }
                    if (!all)
                        continue;

                    // Typing the glyph or emoticon itself puts it first
                    if (hay.size() > whole.size() && hay.compare(0, whole.size(), whole) == 0 &&
                        hay[whole.size()] == ' ') {
                        QString glyph;
                        QString desc;
                        splitLine(index.line(i).trimmed(), glyph, desc);
                        if (glyph.toLower().toStdString() == whole)
                            total += 100;
                    }

                    out.push_back({ total, static_cast<int>(i) });
                }
                return out;
            });

        for (const auto& chunk : perChunk)
            matches.insert(matches.end(), chunk.begin(), chunk.end());

        const auto cmp = [](const Match& a, const Match& b) {
            return a.score != b.score ? a.score > b.score : a.index < b.index;
        };
        const auto keep = std::min(matches.size(), static_cast<size_t>(limit));
        std::partial_sort(matches.begin(), matches.begin() + static_cast<qsizetype>(keep), matches.end(), cmp);
        matches.resize(keep);
    }

    results.reserve(static_cast<qsizetype>(matches.size()));
    for (const auto& m : matches) {
        Entry e;
        parseLine(index.line(static_cast<size_t>(m.index)), e);
        results.append(QVariantMap{
            { u"glyph"_s, e.glyph },
            { u"output"_s, e.output },
            { u"desc"_s, e.desc },
            { u"codepoints"_s, e.codepoints },
            { u"emoticon"_s, e.emoticon },
        });
    }
    qCDebug(lcEmojiIndex) << "Search" << query << "took" << timer.elapsed() << "ms," << results.size() << "results";
    return results;
}

} // namespace caelestia::shell::models
