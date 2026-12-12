#include <QSignalSpy>
#include <QtTest>

#include "glanceregistry.h"

class TestGlanceRegistry : public QObject
{
    Q_OBJECT

private slots:
    void batchesRapidPublications()
    {
        GlanceRegistry registry;
        QSignalSpy changed(
            &registry, &GlanceRegistry::glancesChanged);

        for (int index = 0; index < 40; ++index) {
            registry.registerGlance(
                QStringLiteral("org.bolide.fitness"),
                QStringLiteral("glance-%1").arg(index),
                QVariantMap{
                    {QStringLiteral("title"),
                     QStringLiteral("Glance %1").arg(index)}
                });
        }

        QTest::qWait(120);
        QCOMPARE(changed.count(), 1);
        QCOMPARE(registry.allGlances().size(), 40);
    }
};

QTEST_GUILESS_MAIN(TestGlanceRegistry)
#include "tst_glanceregistry.moc"
