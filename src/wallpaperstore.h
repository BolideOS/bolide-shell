#ifndef WALLPAPERSTORE_H
#define WALLPAPERSTORE_H

#include <QObject>
#include <QUrl>

class WallpaperStore : public QObject
{
    Q_OBJECT

public:
    using QObject::QObject;

    // Deletes one picture of the wallpapers folder with its scene and previews.
    Q_INVOKABLE bool remove(const QUrl &folder, const QString &fileName) const;
};

#endif
