#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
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

    // The detail pages read the nested maps Fitness publishes. Over the real
    // bus they arrive as QDBusArgument unless the registry rebuilds them.
    void nestedMapsAndListsSurviveTheBus()
    {
        QDBusConnection bus = QDBusConnection::sessionBus();
        if (!bus.isConnected())
            QSKIP("no D-Bus session bus (run under dbus-run-session)");

        GlanceRegistry registry;
        QVERIFY(registry.registerService());
        QDBusConnection client = QDBusConnection::connectToBus(
            QDBusConnection::SessionBus,
            QStringLiteral("glance-registry-test-client"));
        QVERIFY(client.isConnected());

        const QVariantMap detail{
            {QStringLiteral("v"), 1},
            {QStringLiteral("available"), true},
            {QStringLiteral("today"),
             QVariantMap{{QStringLiteral("total"), 1208.5}}},
            {QStringLiteral("week"),
             QVariantList{
                 QVariantMap{{QStringLiteral("t"), qint64(5)},
                             {QStringLiteral("active"), 12}},
                 QVariantMap{{QStringLiteral("t"), qint64(6)},
                             {QStringLiteral("active"), 0}}}},
            {QStringLiteral("names"),
             QStringList{QStringLiteral("a"), QStringLiteral("b")}}
        };
        QDBusMessage call = QDBusMessage::createMethodCall(
            bus.baseService(),
            QStringLiteral("/org/bolideos/Glances"),
            QStringLiteral("org.bolideos.Glances"),
            QStringLiteral("registerGlance"));
        call << QStringLiteral("org.bolide.fitness")
             << QStringLiteral("calories")
             << QVariantMap{
                    {QStringLiteral("id"), QStringLiteral("calories")},
                    {QStringLiteral("value"), QStringLiteral("1,208")},
                    {QStringLiteral("detail"), detail}};
        QDBusPendingCall pending = client.asyncCall(call);
        QTRY_VERIFY(pending.isFinished());
        QVERIFY2(!pending.isError(),
                 qPrintable(pending.error().message()));
        QTRY_COMPARE(registry.allGlances().size(), 1);

        const QVariantMap record =
            registry.allGlances().constFirst().toMap();
        QCOMPARE(record.value(QStringLiteral("value")).toString(),
                 QStringLiteral("1,208"));
        const QVariantMap got =
            record.value(QStringLiteral("detail")).toMap();
        QCOMPARE(got.value(QStringLiteral("v")).toInt(), 1);
        QCOMPARE(got.value(QStringLiteral("today")).toMap()
                     .value(QStringLiteral("total")).toDouble(), 1208.5);
        const QVariantList week =
            got.value(QStringLiteral("week")).toList();
        QCOMPARE(week.size(), 2);
        QCOMPARE(week.at(0).toMap()
                     .value(QStringLiteral("active")).toInt(), 12);
        QCOMPARE(got.value(QStringLiteral("names")).toStringList(),
                 (QStringList{QStringLiteral("a"), QStringLiteral("b")}));
        QCOMPARE(registry.glanceValue(QStringLiteral("org.bolide.fitness"),
                                      QStringLiteral("calories"),
                                      QStringLiteral("value")).toString(),
                 QStringLiteral("1,208"));
        QVERIFY(!registry.glanceValue(QStringLiteral("org.bolide.fitness"),
                                      QStringLiteral("steps"),
                                      QStringLiteral("goal")).isValid());
        QDBusConnection::disconnectFromBus(
            QStringLiteral("glance-registry-test-client"));
    }
};

QTEST_GUILESS_MAIN(TestGlanceRegistry)
#include "tst_glanceregistry.moc"
