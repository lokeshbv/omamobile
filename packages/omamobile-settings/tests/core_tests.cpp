// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Marsel Nenaj
#include "backend.h"
#include "deviceinfocontroller.h"
#include "actionrunner.h"
#include "home_guard.h"
#include <QtTest>
#include <QQmlComponent>
#include <memory>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QSaveFile>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QTemporaryDir>

class CoreTests : public QObject {
    Q_OBJECT
private slots:
    void initTestCase() {
        QCoreApplication::setApplicationVersion("0.1.0");
        QVERIFY(m_stubs.isValid());
        const QMap<QString, QByteArray> answers{{"on", R"({"available":true,"limit":90})"}, {"off", R"({"available":false})"}};
        const QMap<QString, QByteArray> batteryAnswers{{"on", R"({"available":true,"percent":73,"status":"Discharging","voltage_v":3.9,"temp_c":25.0})"}, {"off", R"({"available":false})"}};
        const QMap<QString, QByteArray> sshAnswers{{"on", R"({"available":true,"usb":true,"wifi":false,"sshd":"active"})"}, {"off", R"({"available":false,"usb":false,"wifi":false,"sshd":"missing"})"}};
        const QMap<QString, QByteArray> wifiAnswers{{"on", R"({"available":true,"radio_on":true,"connected":{"ssid":"Home","signal":80},"networks":[{"token":"n0","ssid":"Home","signal":80,"secure":true,"known":true,"connected":true},{"token":"n1","ssid":"Cafe","signal":55,"secure":false,"known":false,"connected":false}]})"}, {"off", R"({"available":false,"radio_on":false,"connected":null,"networks":[]})"}};
        const QMap<QString, QByteArray> bluetoothAnswers{{"on", R"({"available":true,"powered":true,"discovering":false,"devices":[{"token":"d0","name":"Headphones","paired":true,"connected":true},{"token":"d1","name":"Keyboard","paired":false,"connected":false}]})"}, {"off", R"({"available":false,"powered":false,"discovering":false,"devices":[]})"}};
        const QMap<QString, QByteArray> usbAnswers{{"on", R"({"available":true,"mode":"ncm-acm","connected":true,"udc_state":"configured","adbd":false})"}, {"off", R"({"available":false,"mode":"","connected":false,"udc_state":"","adbd":false})"}};
        const QMap<QString, QByteArray> lockAnswers{{"on", R"({"available":true,"swipe_up":false})"}, {"off", R"({"available":false,"swipe_up":false})"}};
        const QMap<QString, QByteArray> soundAnswers{{"on", R"({"available":true,"volume":25,"muted":false,"mic_volume":100,"sink":"stub-sink","apps":[]})"}, {"off", R"({"available":false})"}};
        const QMap<QString, QByteArray> ledAnswers{{"on", R"({"available":true,"brightness":0,"max":255})"}, {"off", R"({"available":false})"}};
        for (auto it = answers.begin(); it != answers.end(); ++it) {
            QVERIFY(QDir(m_stubs.path()).mkpath(it.key()));
            QFile f(stubs(it.key()) + "/charge.sh");
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write("printf '%s\\n' '" + it.value() + "'\n");
            QFile b(stubs(it.key()) + "/battery.sh");
            QVERIFY(b.open(QIODevice::WriteOnly));
            b.write("printf '%s\\n' '" + batteryAnswers[it.key()] + "'\n");
            QFile s(stubs(it.key()) + "/ssh.sh");
            QVERIFY(s.open(QIODevice::WriteOnly));
            s.write("printf '%s\\n' '" + sshAnswers[it.key()] + "'\n");
            QFile w(stubs(it.key()) + "/wifi.sh");
            QVERIFY(w.open(QIODevice::WriteOnly));
            w.write("printf '%s\\n' '" + wifiAnswers[it.key()] + "'\n");
            QFile t(stubs(it.key()) + "/bluetooth.sh");
            QVERIFY(t.open(QIODevice::WriteOnly));
            t.write("printf '%s\\n' '" + bluetoothAnswers[it.key()] + "'\n");
            QFile u(stubs(it.key()) + "/usb.sh");
            QVERIFY(u.open(QIODevice::WriteOnly));
            u.write("printf '%s\\n' '" + usbAnswers[it.key()] + "'\n");
            QFile l(stubs(it.key()) + "/lock.sh");
            QVERIFY(l.open(QIODevice::WriteOnly));
            l.write("printf '%s\\n' '" + lockAnswers[it.key()] + "'\n");
            QFile snd(stubs(it.key()) + "/sound.sh");
            QVERIFY(snd.open(QIODevice::WriteOnly));
            snd.write("printf '%s\\n' '" + soundAnswers[it.key()] + "'\n");
            QFile led(stubs(it.key()) + "/led.sh");
            QVERIFY(led.open(QIODevice::WriteOnly));
            led.write("printf '%s\\n' '" + ledAnswers[it.key()] + "'\n");
        }
    }
    void probeShowsConditionalRowsOnlyWhenTheirBackendsSayAvailable() {
        Backend on;
        on.setBackendDir(stubs("on"));
        QCOMPARE(on.rows().size(), 3); // Display, Battery (always listed) and About, before the probes answer
        QTRY_COMPARE(on.rows().size(), 10); // Display, Wi-Fi, Bluetooth, Battery, SSH access, Sound, USB, Lock screen, Notification light and About
        Backend off;
        off.setBackendDir(stubs("off"));
        off.setToolAvailable("battery", true);
        QTRY_COMPARE(off.rows().size(), 3); // the battery probe no longer hides the Battery row
    }
    void navigationRejectsUnknownAndHiddenActions() {
        Backend backend;
        backend.setBackendDir(stubs("off"));
        QVERIFY(backend.catalogProblems().isEmpty());
        QCOMPARE(backend.rows().size(), 3); // the Battery row is always listed, battery probe or not
        backend.setToolAvailable("battery", true);
        QCOMPARE(backend.rows().size(), 3);
        backend.setToolAvailable("battery", false);
        QCOMPARE(backend.rows().size(), 3);
        QVERIFY(!backend.navigate("recording"));
        backend.activate("arbitrary-command");
        QCOMPARE(backend.page(), QString("root"));
        backend.activate("about");
        QCOMPARE(backend.page(), QString("about"));
        backend.activate("about");
        QCOMPARE(backend.page(), QString("about"));
        backend.back();
        QCOMPARE(backend.page(), QString("root"));
    }
    void displayPageGoesBackToRoot() {
        Backend backend;
        backend.setBackendDir(stubs("off"));
        QVERIFY(backend.navigate("display"));
        QCOMPARE(backend.page(), QString("display"));
        backend.back();
        QCOMPARE(backend.page(), QString("root"));
    }
    void batteryPageGoesBackToRoot() {
        Backend backend;
        backend.setBackendDir(stubs("off"));
        QVERIFY(backend.navigate("battery"));
        QCOMPARE(backend.page(), QString("battery"));
        backend.back();
        QCOMPARE(backend.page(), QString("root"));
        backend.search("charge limit");
        QCOMPARE(backend.rows().size(), 1); // always listed (and searchable), even with no battery supply reported;
        QCOMPARE(backend.rows().first().toMap()["id"].toString(), QString("battery")); // the page explains the missing driver
        backend.setToolAvailable("battery", false);
        backend.search("charge limit");
        QCOMPARE(backend.rows().size(), 1);
        QCOMPARE(backend.rows().first().toMap()["id"].toString(), QString("battery"));
    }
    void runnerKnowsBackendsAndRejectsOthers() {
        ActionRunner runner;
        runner.setBackendDir(stubs("off"));
        QSignalSpy done(&runner, &ActionRunner::finished);
        const int bad = runner.run("nope", {"get"});
        const int badArg = runner.run("charge", {"set", "limit", "80;x"});
        const int badToken = runner.run("wifi", {"set", "connect", "HomeNet"});
        const int badMac = runner.run("bluetooth", {"set", "connect", "aa:bb:cc"});
        const int charge = runner.run("charge", {"get"});
        const int battery = runner.run("battery", {"get"});
        const int ssh = runner.run("ssh", {"get"});
        const int wifi = runner.run("wifi", {"get"});
        const int bluetooth = runner.run("bluetooth", {"get"});
        const int usb = runner.run("usb", {"get"});
        const int usbMode = runner.run("usb", {"set", "mode", "ncm-acm"});
        const int lock = runner.run("lock", {"get"});
        const int lockSwipe = runner.run("lock", {"set", "swipe", "on"});
        const int sound = runner.run("sound", {"get"});
        const int soundApp = runner.run("sound", {"set", "app-volume", "7", "33"});
        const int led = runner.run("led", {"get"});
        QTRY_COMPARE(done.count(), 16);
        QMap<int, QString> errors;
        QMap<int, QVariantMap> answers;
        for (const auto &call : done) {
            errors[call.at(2).toInt()] = call.at(1).toMap()["error"].toString();
            answers[call.at(2).toInt()] = call.at(1).toMap();
        }
        QCOMPARE(errors[bad], QString("unknown action"));
        QCOMPARE(errors[badArg], QString("bad argument"));
        QCOMPARE(errors[badToken], QString("bad argument"));
        // a MAC with colons can never cross the runner; only the backend's dN tokens can
        QCOMPARE(errors[badMac], QString("bad argument"));
        // the stub's own answer, so the runner ran the stub and not an installed charge.sh
        QCOMPARE(errors[charge], QString());
        QCOMPARE(answers[charge].value("available"), QVariant(false));
        QCOMPARE(errors[battery], QString());
        QCOMPARE(answers[battery].value("available"), QVariant(false));
        QCOMPARE(errors[ssh], QString());
        QCOMPARE(answers[ssh].value("available"), QVariant(false));
        QCOMPARE(errors[wifi], QString());
        QCOMPARE(answers[wifi].value("available"), QVariant(false));
        QCOMPARE(errors[bluetooth], QString());
        QCOMPARE(answers[bluetooth].value("available"), QVariant(false));
        // the hyphenated mode token crosses the runner: it is the helper's own token
        QCOMPARE(errors[usb], QString());
        QCOMPARE(errors[usbMode], QString());
        QCOMPARE(answers[usb].value("available"), QVariant(false));
        QCOMPARE(errors[lock], QString());
        QCOMPARE(answers[lock].value("available"), QVariant(false));
        QCOMPARE(errors[lockSwipe], QString());
        QCOMPARE(answers[lockSwipe].value("swipe_up"), QVariant(false));
        QCOMPARE(errors[sound], QString());
        QCOMPARE(answers[sound].value("available"), QVariant(false));
        // the four-argument per-app volume call crosses the runner
        QCOMPARE(errors[soundApp], QString());
        QCOMPARE(errors[led], QString());
        QCOMPARE(answers[led].value("available"), QVariant(false));
    }
    void batteryPageLoadsAndShowsTheBackendAnswer_data() {
        QTest::addColumn<QString>("stub");
        QTest::newRow("available") << "on";
        QTest::newRow("not available") << "off";
    }
    void batteryPageLoadsAndShowsTheBackendAnswer() {
        QFETCH(QString, stub);
        ActionRunner runner;
        runner.setBackendDir(stubs(stub));
        Backend backend; // outlives the engine: the style singleton reads it until the engine goes
        backend.setBackendDir(stubs(stub));
        QQmlEngine engine;
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.rootContext()->setContextProperty("actions", &runner);
        QQmlComponent component(&engine, QUrl("qrc:/BatteryPage.qml"));
        std::unique_ptr<QObject> page(component.create());
        QVERIFY2(page, qPrintable(component.errorString()));
        QCOMPARE(page->property("levels").toList().size(), 5);
        // the page runs `battery get` and `charge get` through the runner and leaves "busy" with the stubs' answers
        QTRY_VERIFY(!page->property("busy").toBool());
        if (stub == "on") {
            QVERIFY(page->property("batteryAvailable").toBool());
            QCOMPARE(page->property("percent").toInt(), 73);
            QVERIFY(page->property("available").toBool());
            QCOMPARE(page->property("limit").toInt(), 90);
            QVERIFY(page->property("status").toString().startsWith("Stops charging at this level"));
        } else {
            QVERIFY(!page->property("batteryAvailable").toBool());
            QVERIFY(!page->property("available").toBool());
            QCOMPARE(page->property("status").toString(), QString("No battery driver detected — charge level unavailable"));
        }
        QMetaObject::invokeMethod(page.get(), "applyBattery", QVariant(QVariantMap{{"available", true}, {"percent", 50}, {"status", QStringLiteral("Charging")}, {"voltage_v", 4.1}, {"temp_c", 26.5}}));
        QVERIFY(page->property("batteryAvailable").toBool());
        QCOMPARE(page->property("percent").toInt(), 50);
        QCOMPARE(page->property("batteryStatus").toString(), QString("Charging"));
        QVERIFY(page->property("voltageV").toDouble() == 4.1);
        QVERIFY(page->property("tempC").toDouble() == 26.5);
        QVERIFY(page->property("status").toString() != QString("No battery driver detected — charge level unavailable"));
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"available", true}, {"limit", 85}}));
        QVERIFY(page->property("available").toBool());
        QCOMPARE(page->property("limit").toInt(), 85);
        QVERIFY(page->property("status").toString().startsWith("Stops charging at this level"));
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"available", false}}));
        QCOMPARE(page->property("status").toString(), QString("Settings cannot set a charge limit on this phone."));
        QMetaObject::invokeMethod(page.get(), "applyBattery", QVariant(QVariantMap{{"available", false}}));
        QVERIFY(!page->property("batteryAvailable").toBool());
        QCOMPARE(page->property("percent").toInt(), -1);
        QCOMPARE(page->property("status").toString(), QString("No battery driver detected — charge level unavailable"));
    }
    void sshPageGoesBackToRoot() {
        Backend backend;
        backend.setBackendDir(stubs("off"));
        QVERIFY(backend.navigate("ssh"));
        QCOMPARE(backend.page(), QString("ssh"));
        backend.back();
        QCOMPARE(backend.page(), QString("root"));
    }
    void sshPageLoadsAndShowsTheBackendAnswer_data() {
        QTest::addColumn<QString>("stub");
        QTest::newRow("available") << "on";
        QTest::newRow("not available") << "off";
    }
    void sshPageLoadsAndShowsTheBackendAnswer() {
        QFETCH(QString, stub);
        ActionRunner runner;
        runner.setBackendDir(stubs(stub));
        Backend backend; // outlives the engine: the style singleton reads it until the engine goes
        backend.setBackendDir(stubs(stub));
        QQmlEngine engine;
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.rootContext()->setContextProperty("actions", &runner);
        QQmlComponent component(&engine, QUrl("qrc:/SshPage.qml"));
        std::unique_ptr<QObject> page(component.create());
        QVERIFY2(page, qPrintable(component.errorString()));
        // the page runs `ssh get` through the runner and leaves "busy" with the stub's answer
        QTRY_VERIFY(!page->property("busy").toBool());
        if (stub == "on") {
            QVERIFY(page->property("available").toBool());
            QVERIFY(page->property("usb").toBool());
            QVERIFY(!page->property("wifi").toBool());
            QCOMPARE(page->property("sshd").toString(), QString("active"));
        } else {
            QVERIFY(!page->property("available").toBool());
            QCOMPARE(page->property("sshd").toString(), QString("missing"));
            QCOMPARE(page->property("status").toString(), QString("SSH is unavailable on this phone."));
            // an unavailable page does not arm or run the toggle
            QVERIFY(QMetaObject::invokeMethod(page.get(), "toggle"));
            QVERIFY(!page->property("confirmPending").toBool());
            QVERIFY(!page->property("busy").toBool());
        }
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"available", true}, {"usb", true}, {"wifi", false}, {"sshd", QStringLiteral("active")}}));
        QVERIFY(page->property("available").toBool());
        QVERIFY(!page->property("confirmPending").toBool());
        // two taps: the first only arms the confirmation, the second runs the backend
        QVERIFY(QMetaObject::invokeMethod(page.get(), "toggle"));
        QVERIFY(page->property("confirmPending").toBool());
        QVERIFY(!page->property("busy").toBool());
        QVERIFY(QMetaObject::invokeMethod(page.get(), "toggle"));
        QTRY_VERIFY(!page->property("busy").toBool());
        QVERIFY(!page->property("confirmPending").toBool());
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"available", true}, {"usb", false}, {"wifi", true}, {"sshd", QStringLiteral("active")}}));
        QVERIFY(page->property("wifi").toBool());
        QVERIFY(!page->property("usb").toBool());
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"error", QStringLiteral("could not change SSH over Wi-Fi")}}));
        QCOMPARE(page->property("status").toString(), QString("could not change SSH over Wi-Fi"));
        QVERIFY(!page->property("confirmPending").toBool());
    }
    void lockPageGoesBackToRoot() {
        Backend backend;
        backend.setBackendDir(stubs("off"));
        QVERIFY(backend.navigate("lock"));
        QCOMPARE(backend.page(), QString("lock"));
        backend.back();
        QCOMPARE(backend.page(), QString("root"));
        backend.search("Lock screen");
        QCOMPARE(backend.rows().size(), 0); // hidden from search too while no lock PAM file is reported
        backend.setToolAvailable("lock", true);
        backend.search("Lock screen");
        QCOMPARE(backend.rows().size(), 1);
        QCOMPARE(backend.rows().first().toMap()["id"].toString(), QString("lock"));
    }
    void lockPageLoadsAndShowsTheBackendAnswer_data() {
        QTest::addColumn<QString>("stub");
        QTest::newRow("available") << "on";
        QTest::newRow("not available") << "off";
    }
    void lockPageLoadsAndShowsTheBackendAnswer() {
        QFETCH(QString, stub);
        ActionRunner runner;
        runner.setBackendDir(stubs(stub));
        Backend backend; // outlives the engine: the style singleton reads it until the engine goes
        backend.setBackendDir(stubs(stub));
        QQmlEngine engine;
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.rootContext()->setContextProperty("actions", &runner);
        QQmlComponent component(&engine, QUrl("qrc:/LockPage.qml"));
        std::unique_ptr<QObject> page(component.create());
        QVERIFY2(page, qPrintable(component.errorString()));
        // the page runs `lock get` through the runner and leaves "busy" with the stub's answer
        QTRY_VERIFY(!page->property("busy").toBool());
        if (stub == "on") {
            QVERIFY(page->property("available").toBool());
            QVERIFY(!page->property("swipeUp").toBool());
            QVERIFY(page->property("status").toString().startsWith("Off: the lock screen asks"));
        } else {
            QVERIFY(!page->property("available").toBool());
            QCOMPARE(page->property("status").toString(), QString("Lock settings are unavailable on this phone."));
            // an unavailable page does not arm or run the toggle
            QVERIFY(QMetaObject::invokeMethod(page.get(), "toggle"));
            QVERIFY(!page->property("confirmPending").toBool());
            QVERIFY(!page->property("busy").toBool());
        }
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"available", true}, {"swipe_up", false}}));
        QVERIFY(page->property("available").toBool());
        QVERIFY(!page->property("confirmPending").toBool());
        // two taps: the first only arms the confirmation, the second runs the backend
        QVERIFY(QMetaObject::invokeMethod(page.get(), "toggle"));
        QVERIFY(page->property("confirmPending").toBool());
        QVERIFY(!page->property("busy").toBool());
        QVERIFY(QMetaObject::invokeMethod(page.get(), "toggle"));
        QTRY_VERIFY(!page->property("busy").toBool());
        QVERIFY(!page->property("confirmPending").toBool());
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"available", true}, {"swipe_up", true}}));
        QVERIFY(page->property("swipeUp").toBool());
        QVERIFY(page->property("status").toString().startsWith("On: swiping up on the lock screen"));
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"error", QStringLiteral("could not change swipe-up unlock")}}));
        QCOMPARE(page->property("status").toString(), QString("could not change swipe-up unlock"));
        QVERIFY(!page->property("confirmPending").toBool());
    }
    void usbPageGoesBackToRoot() {
        Backend backend;
        backend.setBackendDir(stubs("off"));
        QVERIFY(backend.navigate("usb"));
        QCOMPARE(backend.page(), QString("usb"));
        backend.back();
        QCOMPARE(backend.page(), QString("root"));
    }
    void usbPageLoadsAndShowsTheBackendAnswer_data() {
        QTest::addColumn<QString>("stub");
        QTest::newRow("available") << "on";
        QTest::newRow("not available") << "off";
    }
    void usbPageLoadsAndShowsTheBackendAnswer() {
        QFETCH(QString, stub);
        ActionRunner runner;
        runner.setBackendDir(stubs(stub));
        Backend backend; // outlives the engine: the style singleton reads it until the engine goes
        backend.setBackendDir(stubs(stub));
        QQmlEngine engine;
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.rootContext()->setContextProperty("actions", &runner);
        QQmlComponent component(&engine, QUrl("qrc:/UsbPage.qml"));
        std::unique_ptr<QObject> page(component.create());
        QVERIFY2(page, qPrintable(component.errorString()));
        // the page runs `usb get` through the runner and leaves "busy" with the stub's answer
        QTRY_VERIFY(!page->property("busy").toBool());
        if (stub == "on") {
            QVERIFY(page->property("available").toBool());
            QCOMPARE(page->property("mode").toString(), QString("ncm-acm"));
            QVERIFY(page->property("connected").toBool());
            QCOMPARE(page->property("udcState").toString(), QString("configured"));
            QVERIFY(!page->property("adbd").toBool());
            QVERIFY(page->property("status").toString().startsWith(QStringLiteral("Connected")));
        } else {
            QVERIFY(!page->property("available").toBool());
            QCOMPARE(page->property("status").toString(), QString("USB is unavailable on this phone."));
            // an unavailable page does not arm or run a mode tap or the ADB row
            QVERIFY(QMetaObject::invokeMethod(page.get(), "tapMode", QVariant(QStringLiteral("charging"))));
            QVERIFY(page->property("confirmMode").toString().isEmpty());
            QVERIFY(!page->property("busy").toBool());
            QVERIFY(QMetaObject::invokeMethod(page.get(), "toggleAdb"));
            QVERIFY(!page->property("busy").toBool());
        }
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"available", true}, {"mode", QStringLiteral("ncm-acm")}, {"connected", true}, {"udc_state", QStringLiteral("configured")}, {"adbd", false}}));
        QVERIFY(page->property("available").toBool());
        QCOMPARE(page->property("mode").toString(), QString("ncm-acm"));
        QVERIFY(page->property("confirmMode").toString().isEmpty());
        // leaving ncm-acm would drop the SSH-over-USB session: two taps, the first only arms it
        QVERIFY(QMetaObject::invokeMethod(page.get(), "tapMode", QVariant(QStringLiteral("charging"))));
        QCOMPARE(page->property("confirmMode").toString(), QString("charging"));
        QVERIFY(!page->property("busy").toBool());
        QVERIFY(page->property("status").toString().contains(QStringLiteral("SSH over USB")));
        QVERIFY(QMetaObject::invokeMethod(page.get(), "tapMode", QVariant(QStringLiteral("charging"))));
        QTRY_VERIFY(!page->property("busy").toBool());
        QVERIFY(page->property("confirmMode").toString().isEmpty());
        // a switch that keeps the session is one tap (the stub answers with its canned mode)
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"available", true}, {"mode", QStringLiteral("charging")}, {"connected", false}, {"udc_state", QStringLiteral("not attached")}, {"adbd", false}}));
        QCOMPARE(page->property("mode").toString(), QString("charging"));
        QVERIFY(!page->property("connected").toBool());
        QVERIFY(QMetaObject::invokeMethod(page.get(), "tapMode", QVariant(QStringLiteral("ncm"))));
        QVERIFY(page->property("confirmMode").toString().isEmpty());
        QTRY_VERIFY(!page->property("busy").toBool());
        // tapping the current mode does nothing
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"available", true}, {"mode", QStringLiteral("ncm")}, {"connected", true}, {"udc_state", QStringLiteral("configured")}, {"adbd", false}}));
        QVERIFY(QMetaObject::invokeMethod(page.get(), "tapMode", QVariant(QStringLiteral("ncm"))));
        QVERIFY(!page->property("busy").toBool());
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"error", QStringLiteral("could not change the USB mode")}}));
        QCOMPARE(page->property("status").toString(), QString("could not change the USB mode"));
        QVERIFY(page->property("confirmMode").toString().isEmpty());
        // no adbd daemon on this stub: the ADB row never runs
        QVERIFY(QMetaObject::invokeMethod(page.get(), "toggleAdb"));
        QVERIFY(!page->property("busy").toBool());
    }
    void wifiPageGoesBackToRoot() {
        Backend backend;
        backend.setBackendDir(stubs("off"));
        QVERIFY(backend.navigate("wifi"));
        QCOMPARE(backend.page(), QString("wifi"));
        backend.back();
        QCOMPARE(backend.page(), QString("root"));
        backend.search("Wi-Fi");
        QCOMPARE(backend.rows().size(), 0); // hidden from search too while nmcli/NetworkManager is unavailable
        backend.setToolAvailable("wifi", true);
        backend.search("Wi-Fi");
        QCOMPARE(backend.rows().size(), 1);
        QCOMPARE(backend.rows().first().toMap()["id"].toString(), QString("wifi"));
    }
    void wifiPageLoadsAndShowsTheBackendAnswer_data() {
        QTest::addColumn<QString>("stub");
        QTest::newRow("available") << "on";
        QTest::newRow("not available") << "off";
    }
    void wifiPageLoadsAndShowsTheBackendAnswer() {
        QFETCH(QString, stub);
        ActionRunner runner;
        runner.setBackendDir(stubs(stub));
        Backend backend; // outlives the engine: the style singleton reads it until the engine goes
        backend.setBackendDir(stubs(stub));
        QQmlEngine engine;
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.rootContext()->setContextProperty("actions", &runner);
        QQmlComponent component(&engine, QUrl("qrc:/WifiPage.qml"));
        std::unique_ptr<QObject> page(component.create());
        QVERIFY2(page, qPrintable(component.errorString()));
        // the page runs `wifi get` through the runner and leaves "busy" with the stub's answer
        QTRY_VERIFY(!page->property("busy").toBool());
        if (stub == "on") {
            QVERIFY(page->property("available").toBool());
            QVERIFY(page->property("radioOn").toBool());
            QCOMPARE(page->property("connectedSsid").toString(), QString("Home"));
            QCOMPARE(page->property("networks").toList().size(), 2);
            QCOMPARE(page->property("status").toString(), QString("Connected to Home."));
        } else {
            QVERIFY(!page->property("available").toBool());
            QVERIFY(!page->property("radioOn").toBool());
            QCOMPARE(page->property("networks").toList().size(), 0);
            QCOMPARE(page->property("status").toString(), QString("Wi-Fi is unavailable on this phone."));
            // an unavailable page does not arm or run a tap
            QVERIFY(QMetaObject::invokeMethod(page.get(), "tapNetwork", QVariant(QVariantMap{{"token", QStringLiteral("n0")}, {"connected", true}})));
            QVERIFY(page->property("confirmToken").toString().isEmpty());
            QVERIFY(!page->property("busy").toBool());
        }
        const QVariantMap connectedNet{{"token", QStringLiteral("n0")}, {"ssid", QStringLiteral("Home")}, {"signal", 80}, {"secure", true}, {"known", true}, {"connected", true}};
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"available", true}, {"radio_on", true}, {"connected", QVariantMap{{"ssid", QStringLiteral("Home")}, {"signal", 80}}}, {"networks", QVariantList{connectedNet}}}));
        QVERIFY(page->property("available").toBool());
        QVERIFY(page->property("radioOn").toBool());
        // disconnecting takes two taps: the first only arms the confirmation
        QVERIFY(QMetaObject::invokeMethod(page.get(), "tapNetwork", QVariant(connectedNet)));
        QCOMPARE(page->property("confirmToken").toString(), QString("n0"));
        QVERIFY(!page->property("busy").toBool());
        QVERIFY(QMetaObject::invokeMethod(page.get(), "tapNetwork", QVariant(connectedNet)));
        QTRY_VERIFY(!page->property("busy").toBool());
        QVERIFY(page->property("confirmToken").toString().isEmpty());
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"available", true}, {"radio_on", false}, {"connected", QVariant()}, {"networks", QVariantList{}}}));
        QVERIFY(!page->property("radioOn").toBool());
        QCOMPARE(page->property("connectedSsid").toString(), QString());
        QCOMPARE(page->property("status").toString(), QString("Wi-Fi is off."));
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"error", QStringLiteral("could not connect to that network")}}));
        QCOMPARE(page->property("status").toString(), QString("could not connect to that network"));
    }
    void bluetoothPageGoesBackToRoot() {
        Backend backend;
        backend.setBackendDir(stubs("off"));
        QVERIFY(backend.navigate("bluetooth"));
        QCOMPARE(backend.page(), QString("bluetooth"));
        backend.back();
        QCOMPARE(backend.page(), QString("root"));
        backend.search("Bluetooth");
        QCOMPARE(backend.rows().size(), 0); // hidden from search too while no controller is reported
        backend.setToolAvailable("bluetooth", true);
        backend.search("Bluetooth");
        QCOMPARE(backend.rows().size(), 1);
        QCOMPARE(backend.rows().first().toMap()["id"].toString(), QString("bluetooth"));
    }
    void bluetoothPageLoadsAndShowsTheBackendAnswer_data() {
        QTest::addColumn<QString>("stub");
        QTest::newRow("available") << "on";
        QTest::newRow("not available") << "off";
    }
    void bluetoothPageLoadsAndShowsTheBackendAnswer() {
        QFETCH(QString, stub);
        ActionRunner runner;
        runner.setBackendDir(stubs(stub));
        Backend backend; // outlives the engine: the style singleton reads it until the engine goes
        backend.setBackendDir(stubs(stub));
        QQmlEngine engine;
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.rootContext()->setContextProperty("actions", &runner);
        QQmlComponent component(&engine, QUrl("qrc:/BluetoothPage.qml"));
        std::unique_ptr<QObject> page(component.create());
        QVERIFY2(page, qPrintable(component.errorString()));
        // the page runs `bluetooth get` through the runner and leaves "busy" with the stub's answer
        QTRY_VERIFY(!page->property("busy").toBool());
        if (stub == "on") {
            QVERIFY(page->property("available").toBool());
            QVERIFY(page->property("powered").toBool());
            QVERIFY(!page->property("discovering").toBool());
            QCOMPARE(page->property("devices").toList().size(), 2);
            QVERIFY(page->property("status").toString().startsWith("Tap a paired device"));
        } else {
            QVERIFY(!page->property("available").toBool());
            QVERIFY(!page->property("powered").toBool());
            QCOMPARE(page->property("devices").toList().size(), 0);
            QCOMPARE(page->property("status").toString(), QString("Bluetooth is unavailable on this phone."));
            // an unavailable page does not arm or run a tap
            QVERIFY(QMetaObject::invokeMethod(page.get(), "tapDevice", QVariant(QVariantMap{{"token", QStringLiteral("d0")}, {"connected", true}})));
            QVERIFY(page->property("confirmToken").toString().isEmpty());
            QVERIFY(!page->property("busy").toBool());
        }
        const QVariantMap connectedDev{{"token", QStringLiteral("d0")}, {"name", QStringLiteral("Headphones")}, {"paired", true}, {"connected", true}};
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"available", true}, {"powered", true}, {"discovering", true}, {"devices", QVariantList{connectedDev}}}));
        QVERIFY(page->property("available").toBool());
        QVERIFY(page->property("discovering").toBool());
        QCOMPARE(page->property("status").toString(), QString("Scanning for devices…"));
        // disconnecting takes two taps: the first only arms the confirmation
        QVERIFY(QMetaObject::invokeMethod(page.get(), "tapDevice", QVariant(connectedDev)));
        QCOMPARE(page->property("confirmToken").toString(), QString("d0"));
        QVERIFY(!page->property("busy").toBool());
        QVERIFY(QMetaObject::invokeMethod(page.get(), "tapDevice", QVariant(connectedDev)));
        QTRY_VERIFY(!page->property("busy").toBool());
        QVERIFY(page->property("confirmToken").toString().isEmpty());
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"available", true}, {"powered", false}, {"discovering", false}, {"devices", QVariantList{}}}));
        QVERIFY(!page->property("powered").toBool());
        QCOMPARE(page->property("status").toString(), QString("Bluetooth is off."));
        QMetaObject::invokeMethod(page.get(), "apply", QVariant(QVariantMap{{"error", QStringLiteral("could not pair that device")}}));
        QCOMPARE(page->property("status").toString(), QString("could not pair that device"));
    }
    void searchHasOnlyImplementedRoutesAndBackClearsIt() {
        Backend backend;
        backend.setBackendDir(stubs("off"));
        backend.search("STORAGE");
        QCOMPARE(backend.rows().size(), 1);
        backend.search("brightness");
        QCOMPARE(backend.rows().size(), 1);
        QCOMPARE(backend.rows().first().toMap()["id"].toString(), QString("display"));
        QVERIFY(backend.searching());
        backend.back();
        QVERIFY(!backend.searching());
        backend.search("nonexistent preference");
        QVERIFY(backend.rows().isEmpty());
        backend.activate("about");
        QCOMPARE(backend.page(), QString("root"));
        backend.search("About");
        backend.activate("about");
        QCOMPARE(backend.page(), QString("about"));
        QVERIFY(!backend.searching());
    }
    void backGoesUpOneLevelAndTheTopLevelGoesHome() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const auto marker = dir.filePath("home");
        const auto command = dir.filePath("omamobile-home");
        {
            QFile script(command);
            QVERIFY(script.open(QIODevice::WriteOnly));
            script.write("#!/bin/sh\necho home >>\"$1\"\n");
        }
        QVERIFY(QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        Backend backend;
        backend.setBackendDir(stubs("off"));
        backend.setHomeCommand({command, marker});
        QSignalSpy home(&backend, &Backend::homeRequested);
        // A page and a search on it: Back leaves the search, then the page.
        backend.activate("about");
        backend.search("storage");
        backend.back();
        QVERIFY(!backend.searching());
        QCOMPARE(backend.page(), QString("about"));
        backend.back();
        QCOMPARE(backend.page(), QString("root"));
        QCOMPARE(home.count(), 0);
        QVERIFY(!QFile::exists(marker));
        // The top level: the home screen, and Settings stays as it is.
        backend.back();
        QCOMPARE(home.count(), 1);
        QCOMPARE(backend.page(), QString("root"));
        QTRY_VERIFY(QFile::exists(marker));
        // A search at the top level is a level of its own.
        backend.search("about");
        backend.back();
        QVERIFY(!backend.searching());
        QCOMPARE(home.count(), 1);
        // Opened at the root again from outside (the launcher) with a page
        // open: the root is the top level, not a page with About behind it.
        backend.activate("about");
        QVERIFY(backend.Open("root"));
        backend.back();
        QCOMPARE(backend.page(), QString("root"));
        QCOMPARE(home.count(), 2);
        // Opened on a page: Back goes to the root first.
        QVERIFY(backend.Open("about"));
        backend.back();
        QCOMPARE(backend.page(), QString("root"));
        QCOMPARE(home.count(), 2);
        // No command (no shell): still no close and no error.
        backend.setHomeCommand({});
        backend.back();
        QCOMPARE(home.count(), 3);
    }
    void iconNamesCannotEscapeResources() {
        Backend backend;
        backend.setBackendDir(stubs("off"));
        QVERIFY(backend.icon("../catalog").isEmpty());
        QVERIFY(backend.icon("unknown").isEmpty());
        QVERIFY(backend.icon("system").startsWith("data:image/svg+xml;base64,"));
    }
    void atomicThemeReplacementIsObserved() {
        const auto directory = QDir::homePath() + "/.local/state/omarchy/current/theme";
        QVERIFY(QDir().mkpath(directory));
        const auto path = directory + "/colors.toml";
        auto save = [&path](const QByteArray &text) {
            QSaveFile file(path);
            return file.open(QIODevice::WriteOnly) && file.write(text) == text.size() && file.commit();
        };
        QVERIFY(save("background = '#112233'\nforeground = '#eeeeee'\naccent = '#66aa88'\n"));
        Backend backend;
        backend.setBackendDir(stubs("off"));
        QCOMPARE(backend.background(), QColor("#112233"));
        QVERIFY(save("background = '#ddeeff'\nforeground = '#112233'\naccent = '#557799'\n"));
        QTRY_COMPARE(backend.background(), QColor("#ddeeff"));
        QCOMPARE(backend.accent(), QColor("#557799"));
        QVERIFY(save("background = 'not-a-color'\n"));
        QTest::qWait(100);
        QCOMPARE(backend.background(), QColor("#ddeeff"));
    }
    void officialFontAndControlTokensObserveAtomicChanges() {
        const auto directory=QDir::homePath()+"/.local/state/omarchy/current/theme";
        QVERIFY(QDir().mkpath(directory));
        const auto save=[](const QString &path,const QByteArray &bytes) {
            QSaveFile file(path);
            return file.open(QIODevice::WriteOnly) && file.write(bytes)==bytes.size() && file.commit();
        };
        QVERIFY(save(directory+"/colors.toml","background='#112233'\nforeground='#eeeeee'\naccent='#66aa88'\nmuted='#778899'\n"));
        QVERIFY(save(directory+"/shell.toml","[font]\nbase-size=12\n[controls]\nnormal-fill-alpha=0.04\n"));
        Backend backend;
        backend.setBackendDir(stubs("off"));
        QCOMPARE(backend.themeTokens()["fontScale"].toDouble(),1.0);
        QCOMPARE(backend.muted(),QColor("#778899"));
        const auto page=backend.page();
        QVERIFY(save(directory+"/shell.toml","[font]\nbase-size=18\nbody=19\n[controls]\nnormal-color='accent'\nnormal-fill-alpha=0.2\nfocus-border-width=2\n"));
        QTRY_COMPARE(backend.themeTokens()["fontScale"].toDouble(),1.5);
        QCOMPARE(backend.themeTokens()["font.body"].toInt(),19);
        QCOMPARE(backend.themeTokens()["focusBorderWidth"].toInt(),2);
        QCOMPARE(backend.page(),page);
    }
    void neutralPreviewAndUnknownValues() {
        DeviceInfoController info(true);
        QSignalSpy changed(&info, &DeviceInfoController::changed);
        info.refresh();
        QCOMPARE(changed.size(), 1);
        QVERIFY(!info.busy());
        QCOMPARE(info.info()["settingsVersion"].toString(), QString("0.1.0"));
        QCOMPARE(info.info()["model"].toString(), QString("Mobile device"));
        QVERIFY(info.info()["storageKnown"].toBool());
        QVERIFY(DeviceInfoController::formatBytes(0).isEmpty());
        QCOMPARE(DeviceInfoController::formatBytes(1000000000), QString("1.0 GB"));
        for (const auto &key : {"serial", "imei", "hostname", "username", "address"})
            QVERIFY(!info.info().contains(key));
    }
    void actualWindowAndReadOnlyAbout() {
        Backend backend;
        backend.setBackendDir(stubs("off"));
        backend.setHomeCommand({});
        DeviceInfoController info(true);
        QQmlApplicationEngine engine;
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.rootContext()->setContextProperty("deviceInfo", &info);
        engine.load(QUrl("qrc:/Main.qml"));
        QCOMPARE(engine.rootObjects().size(), 1);
        auto *window = engine.rootObjects().first();
        auto *search = window->findChild<QObject *>("settingsSearch");
        QVERIFY(search);
        search->setProperty("text", "Storage");
        backend.search("Storage");
        QVERIFY(QMetaObject::invokeMethod(window, "goBack"));
        QVERIFY(!backend.searching());
        QCOMPARE(search->property("text").toString(), QString());
        // Escape (the shell's Back) at the top level asks for the home screen
        // and leaves the window open; it used to close the app.
        QSignalSpy home(&backend, &Backend::homeRequested);
        QVERIFY(QMetaObject::invokeMethod(window, "goBack"));
        QCOMPARE(home.count(), 1);
        QVERIFY(window->property("visible").toBool());
        QVERIFY(backend.navigate("about"));
        QTRY_COMPARE(info.info()["model"].toString(), QString("Mobile device"));

    }
private:
    // Stand-ins for the backend scripts, so no test reads the
    // backend installed on the host: "on" answers like a phone with a battery, a declared charge limit,
    // ufw/sshd present, Wi-Fi/Bluetooth available and a lock PAM file, "off" like any other.
    QString stubs(const QString &name) const { return m_stubs.filePath(name); }
    QTemporaryDir m_stubs;
};
QTEST_MAIN(CoreTests)
#include "core_tests.moc"
