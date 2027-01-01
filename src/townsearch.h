#ifndef TOWNSEARCH_H
#define TOWNSEARCH_H

#include <QByteArray>
#include <QFile>
#include <QObject>
#include <QVariantList>
#include <QVector>

// Finds towns in towns.tsv by the letters typed so far. Spaces, capitals and
// accents don't matter.
class TownSearch : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString source MEMBER m_source)

public:
    using QObject::QObject;

    // The best matches, as { name, otherName, region, zone, latitude,
    // longitude, offset }: offset is the zone's distance from UTC in seconds
    // now.
    Q_INVOKABLE QVariantList search(const QString &text, int limit);

    // The biggest towns of a zone.
    Q_INVOKABLE QVariantList inZone(const QString &zone, int limit);

private:
    struct Region {
        QByteArray name;
        // Its names in small letters.
        QList<QByteArray> letters;
    };
    struct Town {
        int line;
        int letters;
        int people;
        quint16 region;
        quint16 zone;
    };
    struct Hit {
        double score;
        int town;
        int name;
    };
    struct Query;

    bool open();
    Hit exact(const Query &query, int town) const;
    Hit withTypo(const Query &query, int town) const;
    void collect(const QByteArray &part, Hit (TownSearch::*judge)(
                     const Query &, int) const,
                 double topWeight, Query *query) const;
    void add(const Hit &hit, Query *query) const;
    QVariantMap result(int town, int name) const;

    QString m_source = QStringLiteral("/usr/share/bolide-shell/towns.tsv");
    QFile m_file;
    const char *m_data = nullptr;
    QVector<QByteArray> m_zones;
    QVector<Region> m_regions;
    // Biggest first, and one more that marks the end.
    QVector<Town> m_towns;
    // All names in small letters, each after a line break.
    QByteArray m_letters;
};

#endif
