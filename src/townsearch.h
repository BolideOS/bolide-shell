#ifndef TOWNSEARCH_H
#define TOWNSEARCH_H

#include <QByteArray>
#include <QFile>
#include <QObject>
#include <QVariantList>
#include <QVector>

// Finds towns in towns.tsv, typed on the nine keys of a phone: abc is one
// key, def the next. Spaces and accents don't matter.
class TownSearch : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString source MEMBER m_source)

public:
    using QObject::QObject;

    // The best matches, as { name, otherName, region, zone, latitude,
    // longitude, offset, typed }: offset is the zone's distance from UTC in
    // seconds now, typed the part of the name that matches.
    // TEXT is letters, or the digits of their keys.
    Q_INVOKABLE QVariantList search(const QString &text, int limit);

    // The biggest towns of a zone.
    Q_INVOKABLE QVariantList inZone(const QString &zone, int limit);

private:
    struct Region {
        QByteArray name;
        // Its names as in the file, and as phone keys.
        QList<QByteArray> letters;
        QList<QByteArray> keys;
    };
    struct Town {
        int line;
        int keys;
        int people;
        quint16 region;
        quint16 zone;
    };
    // The typed keys are LENGTH letters from TYPED, then letters from MORE.
    struct Hit {
        double score;
        int town;
        int name;
        const char *typed;
        int length;
        const char *more;
    };
    struct Query;

    bool open();
    Hit exact(const Query &query, int town) const;
    Hit withTypo(const Query &query, int town) const;
    void collect(const QByteArray &part, Hit (TownSearch::*judge)(
                     const Query &, int) const,
                 double topWeight, Query *query) const;
    void add(const Hit &hit, Query *query) const;
    QVariantMap result(int town, int name, const QByteArray &typed) const;

    QString m_source = QStringLiteral("/usr/share/bolide-shell/towns.tsv");
    QFile m_file;
    const char *m_data = nullptr;
    QVector<QByteArray> m_zones;
    QVector<Region> m_regions;
    // Biggest first, and one more that marks the end.
    QVector<Town> m_towns;
    // The phone keys of all names, each after a line break.
    QByteArray m_keys;
};

#endif
