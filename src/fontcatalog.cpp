#include "fontcatalog.h"

#include <QFontDatabase>
#include <algorithm>

FontCatalog::FontCatalog(QObject *parent)
    : QObject(parent)
{
    QFontDatabase database;
    m_families = database.families();
    m_families.removeDuplicates();
    std::sort(
        m_families.begin(),
        m_families.end(),
        [](const QString &left, const QString &right) {
            return left.localeAwareCompare(right) < 0;
        });
}
