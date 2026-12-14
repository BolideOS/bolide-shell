import QtQuick 2.9
import QtTest 1.1
import "../src/qml/details/DetailsWeather.js" as Weather
import "../src/qml/details/DetailModel.js" as Model

// The Weather detail pages (GLANCE_DETAILS.md): next five hours, next four
// days, air and comfort, with the empty states. Run with
//   qmltestrunner tests/tst_details_weather.qml
TestCase {
    name: "DetailsWeather"

    // 12 May 2026, 10:30 local.
    readonly property real now: new Date(2026, 4, 12, 10, 30).getTime()
    readonly property real hour: 3600000
    readonly property real day: 86400000

    function hourly(count, startOffsetHours) {
        var list = []
        var first = new Date(2026, 4, 12, 10, 0).getTime()
        for (var i = 0; i < count; i++)
            list.push({ "t": (first + (startOffsetHours + i) * hour) / 1000,
                        "id": 800, "tempK": 294.15 + i, "windMs": 5,
                        "windDeg": 270 })
        return list
    }

    function doc(extra) {
        var d = { "v": 1, "updated": now / 1000 - 600, "hourly": hourly(24, 0),
                  "daily": [], "air": null }
        for (var k in extra)
            d[k] = extra[k]
        return JSON.stringify(d)
    }

    function ctx(json, legacy, fahrenheit) {
        return { "nowMs": now, "use12h": false, "fahrenheit": !!fahrenheit,
                 "forecastJson": json, "legacy": legacy || null }
    }

    function test_hourly_shows_exactly_the_next_five_hours() {
        var pages = Weather.build(ctx(doc({})))
        compare(pages.length, 3)
        compare(pages[0].body.kind, "columns")
        compare(pages[0].body.items.length, 5)
        compare(pages[0].body.items[0].top, "10")
        compare(pages[0].body.items[4].top, "14")
        compare(pages[0].body.items[0].value, "21\u00B0")
        compare(pages[0].body.items[0].bottom, "18")
        verify(pages[0].body.items[0].icon.indexOf("ios-") === 0)
        compare(pages[0].body.items[0].icon, "ios-sunny-outline")
        compare(pages[0].footer, "Wind km/h")
        compare(Model.validatePages(pages).length, 0)
    }

    function test_hourly_skips_hours_that_have_passed() {
        var json = doc({ "hourly": hourly(12, -6) })
        var items = Weather.build(ctx(json))[0].body.items
        compare(items.length, 5)
        compare(items[0].top, "10")
    }

    function test_old_hourly_data_is_an_empty_page_not_old_weather() {
        var json = doc({ "hourly": hourly(6, -20) })
        var page = Weather.build(ctx(json))[0]
        compare(page.body.kind, "text")
        compare(page.body.text, "No hourly forecast")
    }

    function test_imperial_units_follow_the_temperature_unit() {
        var item = Weather.build(ctx(doc({}), null, true))[0].body.items[0]
        compare(item.value, "70\u00B0")
        compare(item.bottom, "11")
        compare(Weather.build(ctx(doc({}), null, true))[0].footer, "Wind mph")
    }

    function test_days_come_from_the_document_when_it_has_them() {
        var daily = []
        for (var i = 0; i < 6; i++)
            daily.push({ "t": (now + i * day) / 1000, "id": 500,
                         "minK": 283.15, "maxK": 291.15 })
        var page = Weather.build(ctx(doc({ "daily": daily })))[1]
        compare(page.body.kind, "rows")
        compare(page.body.items.length, 4)
        compare(page.body.items[0].label, "Tomorrow")
        compare(page.body.items[0].value, "18\u00B0/10\u00B0")
        compare(page.body.items[0].sub, "Rain")
    }

    function test_days_fall_back_to_the_five_asteroidos_days() {
        var legacy = { "day0Ms": new Date(2026, 4, 12, 0, 0).getTime(),
                       "days": [] }
        for (var i = 0; i < 5; i++)
            legacy.days.push({ "id": 800, "minK": 280 + i, "maxK": 290 + i })
        var page = Weather.build(ctx("", legacy))[1]
        compare(page.body.items.length, 4)
        compare(page.body.items[0].label, "Tomorrow")
        compare(page.body.items[3].label, "Saturday")
        compare(page.body.items[0].value, "18\u00B0/8\u00B0")
    }

    function test_legacy_days_that_have_rolled_over_are_dropped() {
        var legacy = { "day0Ms": new Date(2026, 4, 10, 0, 0).getTime(),
                       "days": [] }
        for (var i = 0; i < 5; i++)
            legacy.days.push({ "id": 800, "minK": 280, "maxK": 290 })
        compare(Weather.build(ctx("", legacy))[1].body.items.length, 2)
        legacy.day0Ms = new Date(2026, 4, 1, 0, 0).getTime()
        compare(Weather.build(ctx("", legacy))[1].body.kind, "text")
    }

    function test_days_without_any_data_say_so() {
        var page = Weather.build(ctx(""))[1]
        compare(page.body.kind, "text")
        compare(page.body.text, "No forecast for the next days")
        compare(Weather.build(ctx("", { "day0Ms": 0, "days": [] }))[1].body.kind,
                "text")
    }

    function test_air_page_marks_each_reading_on_its_scale() {
        var air = { "dewPointK": 285.15, "humidityPct": 55, "aqi": 62,
                    "uvIndex": 5 }
        var page = Weather.build(ctx(doc({ "air": air })))[2]
        compare(page.body.kind, "rows")
        var rows = page.body.items
        compare(rows.length, 4)
        compare(rows[0].label, "Dew point")
        compare(rows[0].value, "12\u00B0")
        compare(rows[0].sub, "Pleasant")
        compare(rows[1].value, "55%")
        compare(rows[1].sub, "Comfortable")
        compare(rows[2].value, "62")
        compare(rows[2].sub, "Moderate")
        compare(rows[3].value, "5")
        compare(rows[3].sub, "Moderate")
        for (var i = 0; i < rows.length; i++)
            verify(rows[i].bar.marker >= 0 && rows[i].bar.marker <= 1)
        verify(rows[3].bar.marker > rows[2].bar.marker - 0.5)
        verify(page.footer.indexOf("Updated") === 0)
    }

    function test_uv_and_aqi_category_edges() {
        function uvSub(v) {
            return Weather.build(ctx(doc({ "air": { "uvIndex": v } })))[2]
                .body.items[3].sub
        }
        function aqiSub(v) {
            return Weather.build(ctx(doc({ "air": { "aqi": v } })))[2]
                .body.items[2].sub
        }
        compare(uvSub(2), "Low")
        compare(uvSub(3), "Moderate")
        compare(uvSub(6), "High")
        compare(uvSub(8), "Very high")
        compare(uvSub(11), "Extreme")
        compare(aqiSub(50), "Good")
        compare(aqiSub(51), "Moderate")
        compare(aqiSub(150), "Sensitive")
        compare(aqiSub(301), "Hazardous")
    }

    function test_dew_point_is_derived_from_temperature_and_humidity() {
        // 20 C at 50 % relative humidity: dew point about 9.3 C (Magnus).
        var k = Weather.dewPointK(293.15, 50)
        verify(Math.abs(k - 273.15 - 9.26) < 0.05, "dew point " + (k - 273.15))
        verify(isNaN(Weather.dewPointK(NaN, 50)))
        verify(isNaN(Weather.dewPointK(293.15, 0)))
        var json = doc({ "hourly": hourly(6, 0),
                         "air": { "humidityPct": 30 } })
        var rows = Weather.build(ctx(json))[2].body.items
        compare(rows[0].value, "3\u00B0")
        compare(rows[0].sub, "Dry")
    }

    function test_unknown_readings_show_dashes_not_zero() {
        var page = Weather.build(ctx(doc({ "air": { "aqi": 40 } })))[2]
        var rows = page.body.items
        compare(rows[1].value, "--")
        compare(rows[1].sub, "Not available")
        compare(rows[1].bar.marker, -1)
        compare(rows[3].value, "--")
        compare(rows[2].value, "40")
    }

    function test_air_page_without_any_reading_is_an_empty_page() {
        var page = Weather.build(ctx(doc({ "air": {} })))[2]
        compare(page.body.kind, "text")
        compare(page.body.text, "No air quality data")
        compare(Weather.build(ctx(""))[2].body.kind, "text")
    }

    function test_bad_or_future_documents_are_ignored() {
        var texts = ["", "not json", "{}", "[]", "null",
                     JSON.stringify({ "v": 2, "hourly": hourly(6, 0) }),
                     JSON.stringify({ "hourly": hourly(6, 0) })]
        for (var i = 0; i < texts.length; i++) {
            var pages = Weather.build(ctx(texts[i]))
            compare(pages[0].body.kind, "text", texts[i])
            compare(Model.validatePages(pages).length, 0)
        }
    }

    function test_unknown_fields_in_the_document_are_ignored() {
        var json = doc({ "future": { "x": 1 }, "source": "microcore" })
        compare(Weather.build(ctx(json))[0].body.items.length, 5)
    }

    function test_every_page_is_valid_with_full_and_empty_data() {
        var air = { "dewPointK": 285.15, "humidityPct": 55, "aqi": 62,
                    "uvIndex": 5 }
        var full = Weather.build(ctx(doc({ "air": air })))
        var none = Weather.build(ctx(""))
        compare(Model.validatePages(full).length, 0)
        compare(Model.validatePages(none).length, 0)
        compare(full[0].id, "weather-hourly")
        compare(full[1].id, "weather-days")
        compare(full[2].id, "weather-air")
    }
}
