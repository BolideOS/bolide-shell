#include <QtTest>
#include <QFontDatabase>
#include <QSet>

#include "fontcatalog.h"

class TestFontCatalog : public QObject
{
    Q_OBJECT

private slots:
    void exposesInstalledFamilies();
    void includesRobotoOnlyWhenInstalled();
};

void TestFontCatalog::exposesInstalledFamilies()
{
    FontCatalog catalog;
    const QStringList families = catalog.families();

    QVERIFY(!families.isEmpty());
    QCOMPARE(QSet<QString>(families.cbegin(), families.cend()).size(),
             families.size());
    QVERIFY(!families.contains(QString()));

    for (int i = 1; i < families.size(); ++i)
        QVERIFY(families.at(i - 1).localeAwareCompare(
                    families.at(i)) < 0);
}

void TestFontCatalog::includesRobotoOnlyWhenInstalled()
{
    FontCatalog catalog;
    QFontDatabase database;
    QCOMPARE(catalog.families().contains(QStringLiteral("Roboto Condensed")),
             database.families().contains(
                 QStringLiteral("Roboto Condensed")));
}

QTEST_MAIN(TestFontCatalog)
#include "tst_fontcatalog.moc"
