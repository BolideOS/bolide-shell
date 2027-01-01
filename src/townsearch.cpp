#include "townsearch.h"

#include <QDateTime>
#include <QHash>
#include <QTimeZone>
#include <algorithm>
#include <array>
#include <cstring>

namespace {

// How much of a town's population counts, by where the typed letters are.
const double WholeName = 5;
const double NameStart = 1;
const double WordStart = 0.1;
const double RegionStart = 0.05;
const double InsideName = 0.01;
const double WithTypo = 0.001;

// From this many letters on, one of them may be wrong.
const int TypoLength = 5;

// A letter as a small one, a digit as it is, 0 for anything else.
constexpr std::array<char, 256> smallLetters()
{
    std::array<char, 256> letters{};
    for (int i = 0; i < 26; ++i)
        letters['a' + i] = letters['A' + i] = char('a' + i);
    for (char digit = '0'; digit <= '9'; ++digit)
        letters[digit] = digit;
    return letters;
}
constexpr std::array<char, 256> Small = smallLetters();

inline char small(char c)
{
    return Small[uchar(c)];
}

const char *find(const char *from, const char *end, char c)
{
    const void *found = std::memchr(from, c, size_t(end - from));
    return found ? static_cast<const char *>(found) : end;
}

// The number after the next tab. strtol() takes ten times as long.
inline int number(const char *&at)
{
    while (*at != '\t')
        ++at;
    int value = 0;
    while (*++at >= '0' && *at <= '9')
        value = value * 10 + (*at - '0');
    return value;
}

// How many of the typed letters fit from NAME on. Names end with a line break.
inline int fitting(const char *name, const QByteArray &typed, int from = 0)
{
    int count = 0;
    while (from + count < typed.size() && name[count] == typed[from + count])
        ++count;
    return count;
}

// One wrong, missing, extra or swapped letter in the start of NAME.
bool fitsWithTypo(const char *name, const char *end, const QByteArray &typed)
{
    const int i = fitting(name, typed);
    const auto rest = [&](int inName, int inTyped) {
        return inTyped <= typed.size() && name + inName <= end
            && fitting(name + inName, typed, inTyped) == typed.size() - inTyped;
    };
    return rest(i + 1, i + 1) || rest(i, i + 1) || rest(i + 1, i)
        || (i + 1 < typed.size() && name[i] == typed[i + 1]
            && name[i + 1] == typed[i] && rest(i + 2, i + 2));
}

QByteArray lettersOf(const QByteArray &text)
{
    QByteArray letters;
    for (const char c : text) {
        if (small(c))
            letters += small(c);
    }
    return letters;
}

}

struct TownSearch::Query {
    QByteArray typed;
    int limit;
    // The score of the regions that are typed.
    QHash<int, double> regions;
    QVector<Hit> best;
};

bool TownSearch::open()
{
    if (m_data)
        return true;
    m_file.setFileName(m_source);
    if (!m_file.open(QIODevice::ReadOnly))
        return false;
    m_data = reinterpret_cast<const char *>(m_file.map(0, m_file.size()));
    if (!m_data)
        return false;
    m_letters.resize(int(m_file.size()));
    char *letters = m_letters.data();
    int used = 0;
    const char *end = m_data + m_file.size();
    for (const char *at = m_data, *next; at < end; at = next) {
        next = find(at, end, '\n') + 1;
        if (*at == 'T') {
            const int start = used;
            letters[used++] = '\n';
            const char *c = at + 1;
            for (; c < next && *c != '\t'; ++c)
                letters[used++] = *c == '|' ? '\n' : small(*c);
            Town town = { int(at - m_data), start, 0, 0, 0 };
            town.region = quint16(number(c));
            town.zone = quint16(number(c));
            town.people = number(c);
            m_towns.append(town);
            continue;
        }
        const QByteArray line(at + 1, int(next - at - 2));
        if (*at == 'Z') {
            m_zones.append(line);
        } else if (*at == 'R') {
            const int tab = line.indexOf('\t');
            Region region = { line.left(tab), {} };
            for (const QByteArray &name : line.mid(tab + 1).split('|'))
                region.letters.append(lettersOf(name));
            m_regions.append(region);
        }
    }
    m_towns.append({ 0, used, 0, 0, 0 });
    letters[used++] = '\n';
    m_letters.resize(used);
    return true;
}

// How well a town fits what is typed; score 0 when it doesn't.
TownSearch::Hit TownSearch::exact(const Query &query, int town) const
{
    const QByteArray &typed = query.typed;
    const int length = typed.size();
    const Town &data = m_towns[town];
    const char *letters = m_letters.constData() + data.letters;
    const char *townEnd = m_letters.constData() + m_towns[town + 1].letters;
    // The same names as in the file, where words start with a capital.
    const char *written = m_data + data.line;

    Hit hit = { query.regions.isEmpty() ? 0 : query.regions.value(data.region),
                town, 0 };
    int index = 0;
    for (const char *name = letters + 1, *end; name < townEnd;
         name = end + 1, ++index) {
        end = find(name, townEnd + 1, '\n');
        const auto improve = [&](double weight) {
            if (weight > hit.score)
                hit = { weight, town, index };
        };
        const int start = fitting(name, typed);
        if (start == length) {
            improve(name + length == end ? WholeName : NameStart);
            continue;
        }
        for (const char *at = name + 1; length > 1 && at + length <= end; ++at) {
            if (fitting(at, typed) == length) {
                const char first = written[at - letters];
                improve(first >= 'A' && first <= 'Z' ? WordStart : InsideName);
            }
        }
        // A name and the start of its state: "portland or".
        if (name + start != end || start < 3)
            continue;
        for (const QByteArray &region : m_regions.at(data.region).letters) {
            if (region.startsWith(typed.mid(start)))
                improve(NameStart);
        }
    }
    return hit;
}

TownSearch::Hit TownSearch::withTypo(const Query &query, int town) const
{
    const Town &data = m_towns[town];
    const char *letters = m_letters.constData() + data.letters;
    const char *townEnd = m_letters.constData() + m_towns[town + 1].letters;
    int index = 0;
    for (const char *name = letters + 1, *end; name < townEnd;
         name = end + 1, ++index) {
        end = find(name, townEnd + 1, '\n');
        if (fitsWithTypo(name, end, query.typed))
            return { WithTypo, town, index };
    }
    return {};
}

void TownSearch::add(const Hit &hit, Query *query) const
{
    QVector<Hit> &best = query->best;
    Hit weighed = hit;
    weighed.score *= m_towns[hit.town].people;
    if (weighed.score == 0
        || (best.size() == query->limit
            && weighed.score <= best.constLast().score)
        || std::any_of(best.cbegin(), best.cend(), [&hit](const Hit &listed) {
               return listed.town == hit.town;
           }))
        return;
    best.insert(std::upper_bound(best.begin(), best.end(), weighed,
                                 [](const Hit &a, const Hit &b) {
                                     return a.score > b.score;
                                 }), weighed);
    if (best.size() > query->limit)
        best.removeLast();
}

// Judges the towns that have PART in their names.
void TownSearch::collect(const QByteArray &part,
                         Hit (TownSearch::*judge)(const Query &, int) const,
                         double topWeight, Query *query) const
{
    const Town *town = m_towns.constData();
    const Town *last = town + m_towns.size() - 1;
    const char *letters = m_letters.constData();
    const char *end = letters + m_letters.size();
    for (const char *at = letters;
         (at = static_cast<const char *>(memmem(at, size_t(end - at),
                                                part.constData(),
                                                size_t(part.size()))));
         at = letters + town[1].letters) {
        while (town < last && letters + town[1].letters <= at)
            ++town;
        // The towns from here on are smaller.
        if (town == last
            || (query->best.size() == query->limit
                && town->people * topWeight < query->best.constLast().score))
            break;
        add((this->*judge)(*query, int(town - m_towns.constData())), query);
    }
}

QVariantMap TownSearch::result(int town, int name) const
{
    const char *start = m_data + m_towns[town].line;
    const QList<QByteArray> fields =
        QByteArray(start, int(find(start, m_data + m_file.size(), '\n') - start))
            .split('\t');
    if (fields.size() < 7)
        return {};
    const QList<QByteArray> names = fields.at(4).split('|');
    const QByteArray zone = m_zones.value(m_towns[town].zone);
    const QByteArray other = names.value(name);
    return {
        { QStringLiteral("name"), QString::fromUtf8(names.at(0)) },
        { QStringLiteral("otherName"),
          other == names.at(0) ? QString() : QString::fromUtf8(other) },
        { QStringLiteral("region"),
          QString::fromUtf8(m_regions.value(m_towns[town].region).name) },
        { QStringLiteral("zone"), QString::fromLatin1(zone) },
        { QStringLiteral("latitude"), fields.at(5).toDouble() },
        { QStringLiteral("longitude"), fields.at(6).toDouble() },
        { QStringLiteral("offset"),
          QTimeZone(zone).offsetFromUtc(QDateTime::currentDateTimeUtc()) }
    };
}

QVariantList TownSearch::search(const QString &text, int limit)
{
    Query query = { lettersOf(text.toLatin1()), limit, {}, {} };
    const QByteArray &typed = query.typed;
    const int length = typed.size();
    QVariantList results;
    if (length == 0 || limit < 1 || !open())
        return results;

    // States and countries: "texas" lists its towns. Two letters are too few
    // to mean one.
    QVector<bool> isState(length, false);
    for (int i = 0; length > 2 && i < m_regions.size(); ++i) {
        const Region &region = m_regions.at(i);
        for (const QByteArray &name : region.letters) {
            const double weight =
                name.size() == length ? NameStart : RegionStart;
            if (name.startsWith(typed) && weight > query.regions.value(i))
                query.regions[i] = weight;
            for (int from = 3; from < length; ++from) {
                if (!isState[from] && name.startsWith(typed.at(from)))
                    isState[from] = name.startsWith(typed.mid(from));
            }
        }
    }

    collect(typed, &TownSearch::exact, WholeName, &query);
    for (int from = 3; from < length; ++from) {
        if (isState[from])
            collect('\n' + typed.left(from) + '\n', &TownSearch::exact,
                    NameStart, &query);
    }
    for (int town = 0; !query.regions.isEmpty() && town < m_towns.size() - 1
         && (query.best.size() < limit
             || m_towns[town].people * NameStart
                    >= query.best.constLast().score);
         ++town) {
        if (query.regions.contains(m_towns[town].region))
            add(exact(query, town), &query);
    }
    // With one wrong letter or two swapped ones, one of these parts is right.
    if (query.best.size() < limit && length >= TypoLength) {
        collect(typed.left(length / 2), &TownSearch::withTypo, WithTypo, &query);
        collect(typed.mid(length / 2 + 1), &TownSearch::withTypo, WithTypo,
                &query);
    }
    for (const Hit &hit : qAsConst(query.best))
        results.append(result(hit.town, hit.name));
    return results;
}

QVariantList TownSearch::inZone(const QString &zone, int limit)
{
    QVariantList results;
    const int index = open() ? m_zones.indexOf(zone.toLatin1()) : -1;
    for (int town = 0; index >= 0 && town < m_towns.size() - 1
         && results.size() < limit; ++town) {
        if (m_towns[town].zone == index)
            results.append(result(town, 0));
    }
    return results;
}
