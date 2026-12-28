#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickImageProvider>
#include <QIcon>
#include <QPixmap>
#include <QObject>
#include <QProcess>
#include <QFile>
#include <QDir>
#include <QDirIterator>
#include <QSettings>
#include <QStandardPaths>
#include <QVariantList>
#include <QVariantMap>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTimer>
#include <QDateTime>
#include <QRegularExpression>
#include <QJsonArray>
#include <QStorageInfo>
#include <QDebug>

class IconProvider : public QQuickImageProvider {
public:
    IconProvider() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &requestedSize) override {
        const int sz = (requestedSize.width() > 0) ? requestedSize.width() : 96;
        if (id.startsWith(u'/') && QFile::exists(id)) {
            QPixmap px(id);
            if (!px.isNull()) {
                if (size) *size = px.size();
                return px.scaled(sz, sz, Qt::KeepAspectRatio, Qt::SmoothTransformation);
            }
        }
        QIcon ico = QIcon::fromTheme(id);
        if (ico.isNull()) {
            const QString pix = QStringLiteral("/usr/share/pixmaps/") + id + QStringLiteral(".png");
            if (QFile::exists(pix)) ico = QIcon(pix);
        }
        if (ico.isNull()) {
            const QString svg = QStringLiteral("/usr/share/pixmaps/") + id + QStringLiteral(".svg");
            if (QFile::exists(svg)) ico = QIcon(svg);
        }
        if (ico.isNull()) return {};
        QPixmap px = ico.pixmap(sz, sz);
        if (size) *size = px.size();
        return px;
    }
};

class ShellBridge : public QObject {
    Q_OBJECT
    Q_PROPERTY(int batteryPct READ batteryPct NOTIFY stateChanged)
    Q_PROPERTY(bool charging READ charging NOTIFY stateChanged)
    Q_PROPERTY(int cpuTemp READ cpuTemp NOTIFY stateChanged)
    Q_PROPERTY(int ramPct READ ramPct NOTIFY stateChanged)
    Q_PROPERTY(int brightness READ brightness NOTIFY stateChanged)
    Q_PROPERTY(int volume READ volume NOTIFY stateChanged)
    Q_PROPERTY(bool wifiEnabled READ wifiEnabled NOTIFY stateChanged)
    Q_PROPERTY(bool btEnabled READ btEnabled NOTIFY stateChanged)
    Q_PROPERTY(bool torchOn READ torchOn NOTIFY stateChanged)
    Q_PROPERTY(bool locked READ locked WRITE setLocked NOTIFY lockedChanged)
    Q_PROPERTY(QString wallpaper READ wallpaper NOTIFY configChanged)
    Q_PROPERTY(QString accentColor READ accentColor NOTIFY configChanged)
    Q_PROPERTY(bool darkMode READ darkMode NOTIFY configChanged)
    Q_PROPERTY(QVariantList wallpapers READ wallpapers NOTIFY configChanged)
    Q_PROPERTY(QVariantList widgets READ widgets NOTIFY widgetsChanged)
    Q_PROPERTY(QVariantList favoriteApps READ favoriteApps NOTIFY favoritesChanged)
    Q_PROPERTY(QVariantList folders READ folders NOTIFY favoritesChanged)
    Q_PROPERTY(bool fullScreenMode READ fullScreenMode NOTIFY configChanged)
    Q_PROPERTY(int diskPct READ diskPct NOTIFY stateChanged)
    Q_PROPERTY(QString diskText READ diskText NOTIFY stateChanged)
    Q_PROPERTY(QString mediaTitle READ mediaTitle NOTIFY stateChanged)
    Q_PROPERTY(QString mediaArtist READ mediaArtist NOTIFY stateChanged)
    Q_PROPERTY(bool mediaPlaying READ mediaPlaying NOTIFY stateChanged)
    Q_PROPERTY(QString kernelVersion READ kernelVersion CONSTANT)
    Q_PROPERTY(QVariantList apps READ apps NOTIFY appsChanged)

public:
    explicit ShellBridge(QObject *parent = nullptr) : QObject(parent) {
        loadConfig();
        loadWidgets();
        scanApps();
        scanWallpapers();
        pollSystem();

        auto *timer = new QTimer(this);
        connect(timer, &QTimer::timeout, this, &ShellBridge::pollSystem);
        timer->start(3000);
    }

    int batteryPct() const { return m_batteryPct; }
    bool charging() const { return m_charging; }
    int cpuTemp() const { return m_cpuTemp; }
    int ramPct() const { return m_ramPct; }
    int brightness() const { return m_brightness; }
    int volume() const { return m_volume; }
    bool wifiEnabled() const { return m_wifiEnabled; }
    bool btEnabled() const { return m_btEnabled; }
    bool torchOn() const { return m_torchOn; }
    bool locked() const { return m_locked; }
    QString wallpaper() const { return m_wallpaper; }
    QString accentColor() const { return m_accentColor; }
    bool darkMode() const { return m_darkMode; }
    QVariantList wallpapers() const { return m_wallpapers; }
    QVariantList widgets() const { return m_widgets; }
    QVariantList favoriteApps() const { return m_favoriteApps; }
    QVariantList folders() const { return m_folders; }
    bool fullScreenMode() const { return m_fullScreenMode; }
    int diskPct() const { return m_diskPct; }
    QString diskText() const { return m_diskText; }
    QString mediaTitle() const { return m_mediaTitle; }
    QString mediaArtist() const { return m_mediaArtist; }
    bool mediaPlaying() const { return m_mediaPlaying; }
    QString kernelVersion() const { return m_kernelVersion; }
    QVariantList apps() const { return m_apps; }

    void setLocked(bool v) {
        if (m_locked == v) return;
        m_locked = v;
        emit lockedChanged();
    }

    Q_INVOKABLE void launchApp(const QString &execLine) {
        QString cmd = execLine;
        cmd.remove(QRegularExpression(QStringLiteral("\\s+%[fFuUdDnNickvm]")));
        cmd = cmd.trimmed();
        if (cmd.isEmpty()) return;
        QProcess::startDetached(QStringLiteral("/bin/sh"), {QStringLiteral("-c"), cmd + QStringLiteral(" &")});
    }

    Q_INVOKABLE void setBrightness(int pct) {
        pct = qBound(5, pct, 100);
        m_brightness = pct;
        QProcess::startDetached(QStringLiteral("brightnessctl"), {QStringLiteral("set"), QString::number(pct) + QStringLiteral("%")});
        emit stateChanged();
    }

    Q_INVOKABLE void setVolume(int pct) {
        pct = qBound(0, pct, 100);
        m_volume = pct;
        QProcess::startDetached(QStringLiteral("wpctl"), {QStringLiteral("set-volume"), QStringLiteral("@DEFAULT_AUDIO_SINK@"), QString::number(pct) + QStringLiteral("%")});
        emit stateChanged();
    }

    Q_INVOKABLE void toggleWifi() {
        m_wifiEnabled = !m_wifiEnabled;
        QProcess::startDetached(QStringLiteral("nmcli"), {QStringLiteral("radio"), QStringLiteral("wifi"), m_wifiEnabled ? QStringLiteral("on") : QStringLiteral("off")});
        emit stateChanged();
    }

    Q_INVOKABLE void toggleBt() {
        m_btEnabled = !m_btEnabled;
        QProcess::startDetached(QStringLiteral("bluetoothctl"), {QStringLiteral("power"), m_btEnabled ? QStringLiteral("on") : QStringLiteral("off")});
        emit stateChanged();
    }

    Q_INVOKABLE void toggleTorch() {
        m_torchOn = !m_torchOn;
        QFile f(QStringLiteral("/sys/class/leds/white:flash/brightness"));
        if (f.open(QIODevice::WriteOnly | QIODevice::Text)) {
            f.write(m_torchOn ? "1" : "0");
            f.close();
        } else {
            QProcess::startDetached(QStringLiteral("/bin/sh"), {QStringLiteral("-c"), QStringLiteral("echo %1 | sudo -n tee /sys/class/leds/white:flash/brightness >/dev/null").arg(m_torchOn ? 1 : 0)});
        }
        emit stateChanged();
    }

    Q_INVOKABLE void setAccent(const QString &hex) {
        m_accentColor = hex;
        saveConfig();
        emit configChanged();
    }

    Q_INVOKABLE void setDarkMode(bool d) {
        m_darkMode = d;
        saveConfig();
        emit configChanged();
    }

    Q_INVOKABLE void setWallpaper(const QString &url) {
        m_wallpaper = url;
        saveConfig();
        emit configChanged();
    }

    Q_INVOKABLE void addWidget(const QString &type) {
        QVariantMap w;
        w[QStringLiteral("type")] = type;
        m_widgets.append(w);
        saveWidgets();
        emit widgetsChanged();
    }

    Q_INVOKABLE void removeWidget(int index) {
        if (index < 0 || index >= m_widgets.size()) return;
        m_widgets.removeAt(index);
        saveWidgets();
        emit widgetsChanged();
    }

    Q_INVOKABLE void moveWidget(int from, int to) {
        if (from < 0 || from >= m_widgets.size() || to < 0 || to >= m_widgets.size() || from == to) return;
        m_widgets.move(from, to);
        saveWidgets();
        emit widgetsChanged();
    }

    Q_INVOKABLE void toggleFavorite(const QString &appName) {
        if (m_favorites.contains(appName)) m_favorites.removeAll(appName);
        else m_favorites.append(appName);
        rebuildFavoriteApps();
        saveConfig();
        emit favoritesChanged();
    }

    Q_INVOKABLE bool isFavorite(const QString &appName) const {
        return m_favorites.contains(appName);
    }

    Q_INVOKABLE void toggleFullScreen() {
        m_fullScreenMode = !m_fullScreenMode;
        saveConfig();
        emit configChanged();
    }

    Q_INVOKABLE void mediaAction(const QString &act) {
        // Safe MPRIS2 call via playerctl or qdbus6 (no conflict with Plasma)
        QProcess::startDetached(QStringLiteral("/bin/sh"), {QStringLiteral("-c"),
            QStringLiteral("if command -v playerctl >/dev/null; then playerctl %1; else P=$(qdbus6 | grep -m1 org.mpris.MediaPlayer2.); [ -n \"$P\" ] && qdbus6 \"$P\" /org/mpris/MediaPlayer2 org.mpris.MediaPlayer2.Player.%2; fi")
                .arg(act == QStringLiteral("prev") ? QStringLiteral("previous") : (act == QStringLiteral("next") ? QStringLiteral("next") : QStringLiteral("play-pause")),
                     act == QStringLiteral("prev") ? QStringLiteral("Previous") : (act == QStringLiteral("next") ? QStringLiteral("Next") : QStringLiteral("PlayPause")))
        });
    }

    Q_INVOKABLE void openSettings() {
        QProcess::startDetached(QStringLiteral("plasma-settings"), {});
    }

    Q_INVOKABLE void powerDialog() {
        QProcess::startDetached(QStringLiteral("qdbus6"), {QStringLiteral("org.kde.LogoutPrompt"), QStringLiteral("/LogoutPrompt"), QStringLiteral("org.kde.LogoutPrompt.promptAll")});
    }

signals:
    void stateChanged();
    void lockedChanged();
    void configChanged();
    void widgetsChanged();
    void favoritesChanged();
    void appsChanged();

private:
    QString configPath() const {
        QString dir = QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/v60-shell");
        QDir().mkpath(dir);
        return dir + QStringLiteral("/config.json");
    }

    void loadConfig() {
        QFile f(configPath());
        if (f.open(QIODevice::ReadOnly)) {
            auto obj = QJsonDocument::fromJson(f.readAll()).object();
            if (obj.contains(QStringLiteral("wallpaper"))) m_wallpaper = obj[QStringLiteral("wallpaper")].toString();
            if (obj.contains(QStringLiteral("accent"))) m_accentColor = obj[QStringLiteral("accent")].toString();
            if (obj.contains(QStringLiteral("darkMode"))) m_darkMode = obj[QStringLiteral("darkMode")].toBool();
            if (obj.contains(QStringLiteral("fullScreen"))) m_fullScreenMode = obj[QStringLiteral("fullScreen")].toBool();
            if (obj.contains(QStringLiteral("favorites"))) {
                m_favorites.clear();
                for (const auto &v : obj[QStringLiteral("favorites")].toArray()) {
                    m_favorites.append(v.toString());
                }
            }
            f.close();
        }
        // Fallback: pick existing Plasma wallpaper once so screen looks great immediately
        if (m_wallpaper.isEmpty()) {
            QFile a(QDir::homePath() + QStringLiteral("/.config/plasma-org.kde.plasma.mobileshell-appletsrc"));
            if (a.open(QIODevice::ReadOnly | QIODevice::Text)) {
                while (!a.atEnd()) {
                    QString line = QString::fromUtf8(a.readLine()).trimmed();
                    if (line.startsWith(QStringLiteral("Image=file://"))) {
                        m_wallpaper = line.mid(6);
                        break;
                    }
                }
            }
        }
    }

    void saveConfig() {
        QJsonObject obj;
        obj[QStringLiteral("wallpaper")] = m_wallpaper;
        obj[QStringLiteral("accent")] = m_accentColor;
        obj[QStringLiteral("darkMode")] = m_darkMode;
        obj[QStringLiteral("fullScreen")] = m_fullScreenMode;
        QJsonArray favArr;
        for (const QString &name : m_favorites) favArr.append(name);
        obj[QStringLiteral("favorites")] = favArr;
        QFile f(configPath());
        if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
            f.write(QJsonDocument(obj).toJson());
        }
    }

    QString widgetsPath() const {
        QString dir = QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/v60-shell");
        QDir().mkpath(dir);
        return dir + QStringLiteral("/widgets.json");
    }

    void loadWidgets() {
        QFile f(widgetsPath());
        if (f.open(QIODevice::ReadOnly)) {
            const auto arr = QJsonDocument::fromJson(f.readAll()).array();
            m_widgets.clear();
            for (const auto &v : arr) {
                QVariantMap m;
                m[QStringLiteral("type")] = v.toObject()[QStringLiteral("type")].toString();
                if (!m[QStringLiteral("type")].toString().isEmpty()) m_widgets.append(m);
            }
            f.close();
        } else {
            // Sensible clean defaults on first boot
            QVariantMap t; t[QStringLiteral("type")] = QStringLiteral("telemetry");
            m_widgets.append(t);
            saveWidgets();
        }
    }

    void saveWidgets() {
        QJsonArray arr;
        for (const auto &v : m_widgets) {
            QJsonObject o;
            o[QStringLiteral("type")] = v.toMap()[QStringLiteral("type")].toString();
            arr.append(o);
        }
        QFile f(widgetsPath());
        if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
            f.write(QJsonDocument(arr).toJson());
        }
    }

    QString readSys(const QString &path) const {
        QFile f(path);
        if (!f.open(QIODevice::ReadOnly | QIODevice::Text)) return {};
        return QString::fromUtf8(f.readAll()).trimmed();
    }

    void pollSystem() {
        bool ok = false;
        int cap = readSys(QStringLiteral("/sys/class/power_supply/qcom-battery/capacity")).toInt(&ok);
        if (ok) m_batteryPct = cap;
        QString st = readSys(QStringLiteral("/sys/class/power_supply/qcom-battery/status"));
        if (!st.isEmpty()) m_charging = (st == QStringLiteral("Charging"));

        // Highest CPU thermal zone
        int maxT = 0;
        QDir tzDir(QStringLiteral("/sys/class/thermal"));
        for (const QString &e : tzDir.entryList({QStringLiteral("thermal_zone*")}, QDir::Dirs)) {
            QString ty = readSys(tzDir.filePath(e + QStringLiteral("/type")));
            if (ty.contains(QStringLiteral("cpu")) || ty.contains(QStringLiteral("cluster"))) {
                int t = readSys(tzDir.filePath(e + QStringLiteral("/temp"))).toInt();
                if (t > maxT) maxT = t;
            }
        }
        if (maxT > 0) m_cpuTemp = maxT / 1000;

        // RAM % (procfs returns atEnd()==true before read, so readAll() first!)
        QFile mi(QStringLiteral("/proc/meminfo"));
        if (mi.open(QIODevice::ReadOnly | QIODevice::Text)) {
            long long total = 0, avail = 0;
            const QList<QByteArray> lines = mi.readAll().split('\n');
            for (const QByteArray &bl : lines) {
                QString l = QString::fromUtf8(bl);
                if (l.startsWith(QStringLiteral("MemTotal:"))) total = l.simplified().split(u' ').value(1).toLongLong();
                else if (l.startsWith(QStringLiteral("MemAvailable:"))) avail = l.simplified().split(u' ').value(1).toLongLong();
            }
            if (total > 0) m_ramPct = int((total - avail) * 100 / total);
        }

        // Brightness %
        QProcess bp;
        bp.start(QStringLiteral("brightnessctl"), {QStringLiteral("-m")});
        if (bp.waitForFinished(300)) {
            QStringList cols = QString::fromUtf8(bp.readAllStandardOutput()).trimmed().split(u',');
            if (cols.size() >= 4) {
                QString p = cols[3];
                p.remove(u'%');
                m_brightness = p.toInt();
            }
        }

        // Volume %
        QProcess vp;
        vp.start(QStringLiteral("wpctl"), {QStringLiteral("get-volume"), QStringLiteral("@DEFAULT_AUDIO_SINK@")});
        if (vp.waitForFinished(300)) {
            QString out = QString::fromUtf8(vp.readAllStandardOutput()).trimmed();
            auto m = QRegularExpression(QStringLiteral("([0-9]+\\.[0-9]+)")).match(out);
            if (m.hasMatch()) m_volume = qRound(m.captured(1).toDouble() * 100.0);
        }

        // Torch
        m_torchOn = (readSys(QStringLiteral("/sys/class/leds/white:flash/brightness")).toInt() > 0);

        // Disk usage (/)
        QStorageInfo rootStorage(QStringLiteral("/"));
        if (rootStorage.isValid() && rootStorage.bytesTotal() > 0) {
            const double totalGb = rootStorage.bytesTotal() / (1024.0 * 1024.0 * 1024.0);
            const double usedGb = (rootStorage.bytesTotal() - rootStorage.bytesAvailable()) / (1024.0 * 1024.0 * 1024.0);
            m_diskPct = qBound(0, int(usedGb * 100.0 / totalGb), 100);
            m_diskText = QStringLiteral("%1 GB / %2 GB").arg(usedGb, 0, 'f', 1).arg(totalGb, 0, 'f', 0);
        }

        // MPRIS2 media status (via playerctl if available)
        QProcess mp;
        mp.start(QStringLiteral("playerctl"), {QStringLiteral("metadata"), QStringLiteral("--format"), QStringLiteral("{{status}}|{{title}}|{{artist}}")});
        if (mp.waitForFinished(250) && mp.exitCode() == 0) {
            const QStringList cols = QString::fromUtf8(mp.readAllStandardOutput()).trimmed().split(u'|');
            if (cols.size() >= 3) {
                m_mediaPlaying = (cols[0] == QStringLiteral("Playing"));
                m_mediaTitle = cols[1];
                m_mediaArtist = cols[2];
            }
        } else {
            m_mediaPlaying = false;
            m_mediaTitle.clear();
            m_mediaArtist.clear();
        }

        emit stateChanged();
    }

    void scanApps() {
        QVariantList list;
        QStringList seen;
        const QStringList dirs = {
            QDir::homePath() + QStringLiteral("/.local/share/applications"),
            QStringLiteral("/usr/share/applications")
        };

        for (const QString &d : dirs) {
            QDirIterator it(d, {QStringLiteral("*.desktop")}, QDir::Files);
            while (it.hasNext()) {
                QString path = it.next();
                QFile f(path);
                if (!f.open(QIODevice::ReadOnly | QIODevice::Text)) continue;

                bool inEntry = false, noDisplay = false, hidden = false;
                QString name, exec, icon, type;
                while (!f.atEnd()) {
                    QString line = QString::fromUtf8(f.readLine()).trimmed();
                    if (line.startsWith(u'[')) {
                        inEntry = (line == QStringLiteral("[Desktop Entry]"));
                        continue;
                    }
                    if (!inEntry) continue;
                    if (line.startsWith(QStringLiteral("Name=")) && name.isEmpty()) name = line.mid(5);
                    else if (line.startsWith(QStringLiteral("Exec=")) && exec.isEmpty()) exec = line.mid(5);
                    else if (line.startsWith(QStringLiteral("Icon=")) && icon.isEmpty()) icon = line.mid(5);
                    else if (line.startsWith(QStringLiteral("Type="))) type = line.mid(5);
                    else if (line == QStringLiteral("NoDisplay=true")) noDisplay = true;
                    else if (line == QStringLiteral("Hidden=true")) hidden = true;
                }

                if (type != QStringLiteral("Application") || noDisplay || hidden || name.isEmpty() || exec.isEmpty()) continue;
                QString key = name.toLower();
                if (seen.contains(key)) continue;
                seen.append(key);

                QVariantMap m;
                m[QStringLiteral("name")] = name;
                m[QStringLiteral("exec")] = exec;
                m[QStringLiteral("icon")] = icon;
                m[QStringLiteral("letter")] = name.left(1).toUpper();
                list.append(m);
            }
        }

        std::sort(list.begin(), list.end(), [](const QVariant &a, const QVariant &b) {
            return a.toMap()[QStringLiteral("name")].toString().toLower() <
                   b.toMap()[QStringLiteral("name")].toString().toLower();
        });

        m_apps = list;
        if (m_favorites.isEmpty()) {
            const QStringList preferred = {
                QStringLiteral("terminal"), QStringLiteral("brave"), QStringLiteral("chromium"),
                QStringLiteral("firefox"), QStringLiteral("steam"), QStringLiteral("dolphin"),
                QStringLiteral("camera"), QStringLiteral("cámara"), QStringLiteral("calculator"),
                QStringLiteral("clock"), QStringLiteral("kwrite"), QStringLiteral("spacebar")
            };
            for (const QString &kw : preferred) {
                for (const QVariant &v : m_apps) {
                    const QString nm = v.toMap()[QStringLiteral("name")].toString();
                    if (nm.toLower().contains(kw) && !m_favorites.contains(nm) && m_favorites.size() < 8) {
                        m_favorites.append(nm);
                        break;
                    }
                }
            }
            saveConfig();
        }
        rebuildFavoriteApps();
        rebuildFolders();
        emit appsChanged();
        emit favoritesChanged();
    }

    void rebuildFolders() {
        QVariantList out;
        auto makeFolder = [this](const QString &title, const QStringList &keywords) -> QVariantMap {
            QVariantList items;
            for (const QVariant &v : m_apps) {
                const QString nm = v.toMap()[QStringLiteral("name")].toString().toLower();
                for (const QString &kw : keywords) {
                    if (nm.contains(kw)) {
                        items.append(v);
                        break;
                    }
                }
            }
            QVariantMap f;
            f[QStringLiteral("name")] = title;
            f[QStringLiteral("apps")] = items;
            return f;
        };

        auto games = makeFolder(QStringLiteral("Juegos"), {QStringLiteral("steam"), QStringLiteral("sekiro"), QStringLiteral("game"), QStringLiteral("lutris"), QStringLiteral("retro")});
        if (!games[QStringLiteral("apps")].toList().isEmpty()) out.append(games);

        auto v60 = makeFolder(QStringLiteral("V60"), {QStringLiteral("v60"), QStringLiteral("fsr"), QStringLiteral("mouse"), QStringLiteral("hub"), QStringLiteral("nav")});
        if (!v60[QStringLiteral("apps")].toList().isEmpty()) out.append(v60);

        m_folders = out;
    }

    void rebuildFavoriteApps() {
        QVariantList out;
        for (const QString &fav : m_favorites) {
            for (const QVariant &v : m_apps) {
                if (v.toMap()[QStringLiteral("name")].toString() == fav) {
                    out.append(v);
                    break;
                }
            }
        }
        m_favoriteApps = out;
    }

    void scanWallpapers() {
        QVariantList wps;
        const QStringList roots = {
            QStringLiteral("/usr/share/wallpapers"),
            QDir::homePath() + QStringLiteral("/.local/share/wallpapers"),
            QStandardPaths::writableLocation(QStandardPaths::PicturesLocation),
            QStandardPaths::writableLocation(QStandardPaths::DownloadLocation)
        };
        QStringList seen;
        for (const QString &r : roots) {
            if (r.isEmpty() || !QDir(r).exists()) continue;
            QDirIterator it(r, {QStringLiteral("*.jpg"), QStringLiteral("*.jpeg"), QStringLiteral("*.png"), QStringLiteral("*.webp")}, QDir::Files, QDirIterator::Subdirectories);
            int added = 0;
            while (it.hasNext() && added < 24) {
                QString p = it.next();
                if (seen.contains(p)) continue;
                seen.append(p);
                wps.append(QStringLiteral("file://") + p);
                added++;
            }
        }
        m_wallpapers = wps;
        QProcess up;
        up.start(QStringLiteral("uname"), {QStringLiteral("-r")});
        if (up.waitForFinished(300)) m_kernelVersion = QString::fromUtf8(up.readAllStandardOutput()).trimmed();
    }

    int m_batteryPct = 0;
    bool m_charging = false;
    int m_cpuTemp = 0;
    int m_ramPct = 0;
    int m_brightness = 60;
    int m_volume = 50;
    bool m_wifiEnabled = true;
    bool m_btEnabled = true;
    bool m_torchOn = false;
    bool m_locked = false;
    QString m_wallpaper;
    QString m_accentColor = QStringLiteral("#4C8DFF");
    bool m_darkMode = true;
    QVariantList m_wallpapers;
    QVariantList m_widgets;
    QStringList m_favorites;
    QVariantList m_favoriteApps;
    QVariantList m_folders;
    bool m_fullScreenMode = false;
    int m_diskPct = 0;
    QString m_diskText = QStringLiteral("-- / --");
    QString m_mediaTitle;
    QString m_mediaArtist;
    bool m_mediaPlaying = false;
    QString m_kernelVersion = QStringLiteral("7.2");
    QVariantList m_apps;
};

int main(int argc, char *argv[]) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("v60-shell"));

    // Use real system icon theme (from kdeglobals or breeze-dark)
    QIcon::setThemeSearchPaths({
        QDir::homePath() + QStringLiteral("/.local/share/icons"),
        QDir::homePath() + QStringLiteral("/.local/share/flatpak/exports/share/icons"),
        QStringLiteral("/var/lib/flatpak/exports/share/icons"),
        QStringLiteral("/usr/share/icons"),
        QStringLiteral("/usr/share/pixmaps")
    });
    QSettings kdeglobals(QDir::homePath() + QStringLiteral("/.config/kdeglobals"), QSettings::IniFormat);
    QString iconTheme = kdeglobals.value(QStringLiteral("Icons/Theme"), QStringLiteral("breeze-dark")).toString();
    QIcon::setThemeName(iconTheme);
    QIcon::setFallbackThemeName(QStringLiteral("breeze"));

    ShellBridge bridge;
    QQmlApplicationEngine engine;
    engine.addImageProvider(QStringLiteral("icon"), new IconProvider());
    engine.rootContext()->setContextProperty(QStringLiteral("Shell"), &bridge);
    engine.load(QUrl(QStringLiteral("qrc:/qt/qml/V60Shell/qml/Main.qml")));

    if (engine.rootObjects().isEmpty()) return -1;
    return app.exec();
}

#include "main.moc"
