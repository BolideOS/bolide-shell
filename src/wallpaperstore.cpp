#include "wallpaperstore.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>

bool WallpaperStore::remove(const QUrl &folder, const QString &fileName) const
{
    const QString name = QFileInfo(fileName).completeBaseName();
    const QDir root(folder.toLocalFile());
    if (!folder.isLocalFile() || name.isEmpty()
        || QFileInfo(fileName).fileName() != fileName
        || !root.exists(QStringLiteral("full/") + fileName))
        return false;

    // The full pictures go last, so a failed attempt can be repeated.
    QStringList sizes = root.entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    sizes.removeAll(QStringLiteral("full"));
    sizes.append(QStringLiteral("full"));
    bool removed = true;
    for (const QString &size : qAsConst(sizes)) {
        const QDir files(root.filePath(size));
        for (const QFileInfo &file : files.entryInfoList(QDir::Files)) {
            if (file.completeBaseName() == name)
                removed = QFile::remove(file.filePath()) && removed;
        }
    }
    return removed;
}
