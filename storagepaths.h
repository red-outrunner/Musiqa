#pragma once
#include <QSettings>

namespace StoragePaths {
// Set once during startup, before constructing any models or worker threads.
void configureWindows();
void selectLibrary(const QString &id);
QSettings preferences();
QString fileBase(const QSettings &settings);
QString cacheDirectory();
bool offerLegacyImport();

// Also exercised on non-Windows builders with temporary directories.
QString windowsDirectory(const QString &localAppData);
bool importLibrary(const QString &source, const QString &destination, const QString &name);
}
