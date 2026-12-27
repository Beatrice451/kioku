#pragma once
#include <QString>

QString local_url(const QString &path);
QString local_path(const QString &url);
QString stage_image(const QString &source, const QString &crop);
int launch(const QString &path);
