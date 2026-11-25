#ifndef FONTCATALOG_H
#define FONTCATALOG_H

#include <QObject>
#include <QStringList>

class FontCatalog : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QStringList families READ families CONSTANT)

public:
    explicit FontCatalog(QObject *parent = nullptr);

    QStringList families() const { return m_families; }

private:
    QStringList m_families;
};

#endif
