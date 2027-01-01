#include <QtTest>

#include "townsearch.h"

class TestTownSearch : public QObject
{
    Q_OBJECT

private slots:
    void initTestCase();
    void theTownIsNearTheTop_data();
    void theTownIsNearTheTop();
    void digitsAndLettersFindTheSame();
    void showsWhatWasTyped();
    void nothingMatchesNonsense();
    void listsTheBiggestTownsOfAZone();

private:
    TownSearch m_towns;
};

void TestTownSearch::initTestCase()
{
    m_towns.setProperty("source", QStringLiteral(TOWNS_TSV));
    QVERIFY(!m_towns.search(QStringLiteral("a"), 1).isEmpty());
}

void TestTownSearch::theTownIsNearTheTop_data()
{
    QTest::addColumn<QString>("typed");
    QTest::addColumn<QString>("name");
    QTest::addColumn<QString>("zone");
    const auto row = [](const char *typed, const char *name, const char *zone) {
        QTest::newRow(typed) << typed << name << zone;
    };
    row("sea", "Seattle", "America/Los_Angeles");
    row("issaq", "Issaquah", "America/Los_Angeles");
    // Other names, accents and apostrophes
    row("bombay", "Mumbai", "Asia/Kolkata");
    row("zurich", "Z\u00FCrich", "Europe/Zurich");
    // Inside a name
    row("janeiro", "Rio de Janeiro", "America/Sao_Paulo");
    // The state tells towns of one name apart
    row("portlandor", "Portland", "America/Los_Angeles");
    row("portlandme", "Portland", "America/New_York");
    // A wrong, missing, extra and swapped letter
    row("sydnay", "Sydney", "Australia/Sydney");
    row("seatle", "Seattle", "America/Los_Angeles");
    row("seatttle", "Seattle", "America/Los_Angeles");
    row("seatlte", "Seattle", "America/Los_Angeles");
    // Zones and states
    row("pacific", "Los Angeles", "America/Los_Angeles");
    row("utc", "UTC", "UTC");
    row("texas", "Houston", "America/Chicago");
}

void TestTownSearch::theTownIsNearTheTop()
{
    QFETCH(QString, typed);
    QFETCH(QString, name);
    QFETCH(QString, zone);
    QStringList found;
    for (const QVariant &town : m_towns.search(typed, 20).mid(0, 3)) {
        const QVariantMap map = town.toMap();
        if (map.value("name") == name && map.value("zone") == zone)
            return;
        found += map.value("name").toString() + " " + map.value("zone").toString();
    }
    QFAIL(qPrintable(found.join(", ")));
}

void TestTownSearch::digitsAndLettersFindTheSame()
{
    QCOMPARE(m_towns.search(QStringLiteral("7328"), 10),
             m_towns.search(QStringLiteral("Seat"), 10));
}

void TestTownSearch::showsWhatWasTyped()
{
    const auto typed = [this](const char *keys) {
        return m_towns.search(QLatin1String(keys), 1).value(0).toMap()
            .value("typed").toString();
    };
    QCOMPARE(typed("7328"), QStringLiteral("Seat"));
    QCOMPARE(typed("6399"), QStringLiteral("New Y"));
}

void TestTownSearch::nothingMatchesNonsense()
{
    QVERIFY(m_towns.search(QStringLiteral("99999999999"), 5).isEmpty());
    QVERIFY(m_towns.search(QString(), 5).isEmpty());
    QVERIFY(m_towns.inZone(QStringLiteral("Mars/Olympus"), 5).isEmpty());
}

void TestTownSearch::listsTheBiggestTownsOfAZone()
{
    const QVariantList towns = m_towns.inZone(
        QStringLiteral("America/Los_Angeles"), 3);
    QCOMPARE(towns.size(), 3);
    QCOMPARE(towns.at(0).toMap().value("name").toString(),
             QStringLiteral("Los Angeles"));
}

QTEST_GUILESS_MAIN(TestTownSearch)
#include "tst_townsearch.moc"
