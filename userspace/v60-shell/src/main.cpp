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
    Q_PROPERTY(QString ramText READ ramText NOTIFY stateChanged)
    Q_PROPERTY(QVariantList recentTasks READ recentTasks NOTIFY tasksChanged)
    Q_PROPERTY(int brightness READ brightness NOTIFY stateChanged)
    Q_PROPERTY(int volume READ volume NOTIFY stateChanged)
    Q_PROPERTY(bool audioMuted READ audioMuted NOTIFY stateChanged)
    Q_PROPERTY(QString ringerMode READ ringerMode NOTIFY stateChanged)
    Q_PROPERTY(QString audioSink READ audioSink NOTIFY stateChanged)
    Q_PROPERTY(bool wifiEnabled READ wifiEnabled NOTIFY stateChanged)
    Q_PROPERTY(QString wifiSsid READ wifiSsid NOTIFY stateChanged)
    Q_PROPERTY(QString wifiIp READ wifiIp NOTIFY stateChanged)
    Q_PROPERTY(bool btEnabled READ btEnabled NOTIFY stateChanged)
    Q_PROPERTY(QVariantList btDevices READ btDevices NOTIFY stateChanged)
    Q_PROPERTY(QString swapText READ swapText NOTIFY stateChanged)
    Q_PROPERTY(QString rootDevice READ rootDevice NOTIFY stateChanged)
    Q_PROPERTY(QString fsType READ fsType NOTIFY stateChanged)
    Q_PROPERTY(QString diagLog READ diagLog NOTIFY diagChanged)
    Q_PROPERTY(bool sshActive READ sshActive NOTIFY stateChanged)
    Q_PROPERTY(int aptUpdates READ aptUpdates NOTIFY stateChanged)
    Q_PROPERTY(bool torchOn READ torchOn NOTIFY stateChanged)
    Q_PROPERTY(QString cpuGovernor READ cpuGovernor NOTIFY stateChanged)
    Q_PROPERTY(QString cpuFreqText READ cpuFreqText NOTIFY stateChanged)
    Q_PROPERTY(QString batteryStatus READ batteryStatus NOTIFY stateChanged)
    Q_PROPERTY(double batteryVoltage READ batteryVoltage NOTIFY stateChanged)
    Q_PROPERTY(int batteryTempC READ batteryTempC NOTIFY stateChanged)
    Q_PROPERTY(bool locked READ locked WRITE setLocked NOTIFY lockedChanged)
    Q_PROPERTY(QString wallpaper READ wallpaper NOTIFY configChanged)
    Q_PROPERTY(QString accentColor READ accentColor NOTIFY configChanged)
    Q_PROPERTY(bool darkMode READ darkMode NOTIFY configChanged)
    Q_PROPERTY(QVariantList wallpapers READ wallpapers NOTIFY configChanged)
    Q_PROPERTY(QVariantList widgets READ widgets NOTIFY widgetsChanged)
    Q_PROPERTY(QVariantList favoriteApps READ favoriteApps NOTIFY favoritesChanged)
    Q_PROPERTY(QVariantList folders READ folders NOTIFY favoritesChanged)
    Q_PROPERTY(QVariantList homeItems READ homeItems NOTIFY layoutChanged)
    Q_PROPERTY(QVariantList dockItems READ dockItems NOTIFY layoutChanged)
    Q_PROPERTY(int homePages READ homePages NOTIFY layoutChanged)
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
        loadFolders();
        loadLayout();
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
    QString ramText() const { return m_ramText; }
    QVariantList recentTasks() const { return m_recentTasks; }
    int brightness() const { return m_brightness; }
    int volume() const { return m_volume; }
    bool audioMuted() const { return m_audioMuted; }
    QString ringerMode() const { return m_ringerMode; }
    QString audioSink() const { return m_audioSink; }
    bool wifiEnabled() const { return m_wifiEnabled; }
    QString wifiSsid() const { return m_wifiSsid; }
    QString wifiIp() const { return m_wifiIp; }
    bool btEnabled() const { return m_btEnabled; }
    QVariantList btDevices() const { return m_btDevices; }
    QString swapText() const { return m_swapText; }
    QString rootDevice() const { return m_rootDevice; }
    QString fsType() const { return m_fsType; }
    QString diagLog() const { return m_diagLog; }
    bool sshActive() const { return m_sshActive; }
    int aptUpdates() const { return m_aptUpdates; }
    bool torchOn() const { return m_torchOn; }
    QString cpuGovernor() const { return m_cpuGovernor; }
    QString cpuFreqText() const { return m_cpuFreqText; }
    QString batteryStatus() const { return m_batteryStatus; }
    double batteryVoltage() const { return m_batteryVoltage; }
    int batteryTempC() const { return m_batteryTempC; }
    bool locked() const { return m_locked; }
    QString wallpaper() const { return m_wallpaper; }
    QString accentColor() const { return m_accentColor; }
    bool darkMode() const { return m_darkMode; }
    QVariantList wallpapers() const { return m_wallpapers; }
    QVariantList widgets() const { return m_widgets; }
    QVariantList favoriteApps() const { return m_favoriteApps; }
    QVariantList folders() const { return m_folders; }
    QVariantList homeItems() const { return m_homeItems; }
    QVariantList dockItems() const { return m_dockItems; }
    int homePages() const { return m_homePages; }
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
        qint64 pid = 0;
        QProcess::startDetached(QStringLiteral("/bin/sh"), {QStringLiteral("-c"), cmd}, QString(), &pid);
        // Track launched app in recentTasks (matched back to m_apps for name/icon)
        QString name = cmd.split(u' ').first();
        QString icon;
        for (const QVariant &v : m_apps) {
            const auto m = v.toMap();
            if (m[QStringLiteral("exec")].toString().contains(execLine.left(18))) {
                name = m[QStringLiteral("name")].toString();
                icon = m[QStringLiteral("icon")].toString();
                break;
            }
        }
        for (int i = m_recentTasks.size() - 1; i >= 0; --i) {
            if (m_recentTasks[i].toMap()[QStringLiteral("name")].toString() == name) m_recentTasks.removeAt(i);
        }
        QVariantMap t;
        t[QStringLiteral("name")] = name;
        t[QStringLiteral("exec")] = execLine;
        t[QStringLiteral("icon")] = icon;
        t[QStringLiteral("pid")] = pid;
        t[QStringLiteral("memMb")] = 0;
        m_recentTasks.prepend(t);
        emit tasksChanged();
    }

    Q_INVOKABLE void closeTask(int index) {
        if (index < 0 || index >= m_recentTasks.size()) return;
        const qint64 pid = m_recentTasks[index].toMap()[QStringLiteral("pid")].toLongLong();
        if (pid > 1) {
            QProcess::startDetached(QStringLiteral("kill"), {QStringLiteral("-TERM"), QString::number(pid)});
        }
        m_recentTasks.removeAt(index);
        emit tasksChanged();
    }

    Q_INVOKABLE void clearAllTasks() {
        for (const QVariant &v : m_recentTasks) {
            const qint64 pid = v.toMap()[QStringLiteral("pid")].toLongLong();
            if (pid > 1) QProcess::startDetached(QStringLiteral("kill"), {QStringLiteral("-TERM"), QString::number(pid)});
        }
        m_recentTasks.clear();
        emit tasksChanged();
    }

    Q_INVOKABLE void takeScreenshot() {
        const QString pics = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
        QDir().mkpath(pics);
        const QString out = pics + QStringLiteral("/v60_") + QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss")) + QStringLiteral(".png");
        QProcess::startDetached(QStringLiteral("spectacle"), {QStringLiteral("-b"), QStringLiteral("-n"), QStringLiteral("-f"), QStringLiteral("-o"), out});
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
        if (pct > 0 && m_audioMuted) {
            m_audioMuted = false;
            m_ringerMode = QStringLiteral("sound");
            QProcess::startDetached(QStringLiteral("wpctl"), {QStringLiteral("set-mute"), QStringLiteral("@DEFAULT_AUDIO_SINK@"), QStringLiteral("0")});
        }
        QProcess::startDetached(QStringLiteral("wpctl"), {QStringLiteral("set-volume"), QStringLiteral("@DEFAULT_AUDIO_SINK@"), QString::number(pct) + QStringLiteral("%")});
        emit stateChanged();
    }

    Q_INVOKABLE void toggleMute() {
        m_audioMuted = !m_audioMuted;
        m_ringerMode = m_audioMuted ? QStringLiteral("mute") : QStringLiteral("sound");
        QProcess::startDetached(QStringLiteral("wpctl"), {QStringLiteral("set-mute"), QStringLiteral("@DEFAULT_AUDIO_SINK@"), m_audioMuted ? QStringLiteral("1") : QStringLiteral("0")});
        emit stateChanged();
    }

    Q_INVOKABLE void setRingerMode(const QString &mode) {
        m_ringerMode = mode;
        if (mode == QStringLiteral("mute")) {
            m_audioMuted = true;
            QProcess::startDetached(QStringLiteral("wpctl"), {QStringLiteral("set-mute"), QStringLiteral("@DEFAULT_AUDIO_SINK@"), QStringLiteral("1")});
        } else {
            m_audioMuted = false;
            QProcess::startDetached(QStringLiteral("wpctl"), {QStringLiteral("set-mute"), QStringLiteral("@DEFAULT_AUDIO_SINK@"), QStringLiteral("0")});
        }
        emit stateChanged();
    }

    Q_INVOKABLE void openAudioMixer() {
        QProcess::startDetached(QStringLiteral("/bin/sh"), {QStringLiteral("-c"),
            QStringLiteral("if command -v pavucontrol >/dev/null; then pavucontrol & else plasma-settings -m kcm_pulseaudio & fi")});
    }

    Q_INVOKABLE void powerOff() {
        QProcess::startDetached(QStringLiteral("systemctl"), {QStringLiteral("poweroff")});
    }

    Q_INVOKABLE void rebootDevice() {
        QProcess::startDetached(QStringLiteral("systemctl"), {QStringLiteral("reboot")});
    }

    Q_INVOKABLE void rebootRecovery() {
        QProcess::startDetached(QStringLiteral("systemctl"), {QStringLiteral("reboot"), QStringLiteral("recovery")});
    }

    Q_INVOKABLE void rebootBootloader() {
        QProcess::startDetached(QStringLiteral("systemctl"), {QStringLiteral("reboot"), QStringLiteral("bootloader")});
    }

    Q_INVOKABLE void restartShell() {
        QProcess::startDetached(QStringLiteral("/bin/sh"), {QStringLiteral("-c"),
            QStringLiteral("sleep 0.3 && exec /usr/local/bin/v60-shell >/tmp/v60_shell.log 2>&1")});
        QCoreApplication::quit();
    }

    Q_INVOKABLE void openWifiSettings() {
        QProcess::startDetached(QStringLiteral("plasma-settings"), {QStringLiteral("-m"), QStringLiteral("kcm_mobile_wifi")});
    }

    Q_INVOKABLE void openBtSettings() {
        QProcess::startDetached(QStringLiteral("plasma-settings"), {QStringLiteral("-m"), QStringLiteral("kcm_bluetooth")});
    }

    Q_INVOKABLE void toggleAirplane(bool on) {
        m_wifiEnabled = !on;
        m_btEnabled = !on;
        QProcess::startDetached(QStringLiteral("nmcli"), {QStringLiteral("radio"), QStringLiteral("all"), on ? QStringLiteral("off") : QStringLiteral("on")});
        emit stateChanged();
    }

    Q_INVOKABLE void openFileManager() {
        QProcess::startDetached(QStringLiteral("/bin/sh"), {QStringLiteral("-c"),
            QStringLiteral("if command -v filelight >/dev/null; then filelight & else dolphin ~ & fi")});
    }

    Q_INVOKABLE void runDiagnostics(const QString &tab) {
        QString cmd;
        if (tab == QStringLiteral("journal")) {
            cmd = QStringLiteral("journalctl -p err -n 12 --no-pager 2>&1");
        } else if (tab == QStringLiteral("thermal")) {
            cmd = QStringLiteral("for z in /sys/class/thermal/thermal_zone*; do echo \"$(cat $z/type 2>/dev/null): $(( $(cat $z/temp 2>/dev/null || echo 0) / 1000 ))C\"; done | head -n 14");
        } else {
            cmd = QStringLiteral("dmesg | tail -n 14 2>&1");
        }
        QProcess p;
        p.start(QStringLiteral("/bin/sh"), {QStringLiteral("-c"), cmd});
        if (p.waitForFinished(1200)) {
            QString out = QString::fromUtf8(p.readAllStandardOutput()).trimmed();
            m_diagLog = out.isEmpty() ? QStringLiteral("(sin salidas / requiere permisos)") : out;
        } else {
            m_diagLog = QStringLiteral("(timeout leyendo logs)");
        }
        emit diagChanged();
    }

    Q_INVOKABLE void checkAptUpdates() {
        QProcess p;
        p.start(QStringLiteral("/bin/sh"), {QStringLiteral("-c"), QStringLiteral("apt list --upgradable 2>/dev/null | grep -c upgradable || echo 0")});
        if (p.waitForFinished(1800)) {
            m_aptUpdates = QString::fromUtf8(p.readAllStandardOutput()).trimmed().toInt();
            emit stateChanged();
        }
    }

    Q_INVOKABLE void openAptUpgrade() {
        QProcess::startDetached(QStringLiteral("qmlkonsole"), {QStringLiteral("-e"), QStringLiteral("sh"), QStringLiteral("-c"), QStringLiteral("sudo apt update && sudo apt upgrade; read -p 'Enter...' _")});
    }

    Q_INVOKABLE void exportSystemReport() {
        const QString out = QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation) +
            QStringLiteral("/v60_report_") + QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss")) + QStringLiteral(".txt");
        QDir().mkpath(QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation));
        QProcess::startDetached(QStringLiteral("/bin/sh"), {QStringLiteral("-c"),
            QStringLiteral("{ uname -a; free -h; df -h /; dmesg | tail -n 120; } > '%1' 2>&1").arg(out)});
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

    Q_INVOKABLE void addFavoriteAt(const QString &appName, int index) {
        m_favorites.removeAll(appName);
        int pos = qBound(0, index, m_favorites.size());
        m_favorites.insert(pos, appName);
        rebuildFavoriteApps();
        saveConfig();
        emit favoritesChanged();
    }

    Q_INVOKABLE void moveFavorite(int from, int to) {
        if (from < 0 || from >= m_favorites.size() || to < 0 || to >= m_favorites.size() || from == to) return;
        m_favorites.move(from, to);
        rebuildFavoriteApps();
        saveConfig();
        emit favoritesChanged();
    }

    Q_INVOKABLE void addAppToFolder(const QString &folderName, const QString &appName) {
        for (int i = 0; i < m_folderDefs.size(); ++i) {
            auto f = m_folderDefs[i].toMap();
            if (f[QStringLiteral("name")].toString() == folderName) {
                QStringList apps = f[QStringLiteral("apps")].toStringList();
                if (!apps.contains(appName)) apps.append(appName);
                f[QStringLiteral("apps")] = apps;
                m_folderDefs[i] = f;
                saveFolders();
                rebuildFolders();
                emit favoritesChanged();
                return;
            }
        }
    }

    Q_INVOKABLE void removeAppFromFolder(const QString &folderName, const QString &appName) {
        for (int i = 0; i < m_folderDefs.size(); ++i) {
            auto f = m_folderDefs[i].toMap();
            if (f[QStringLiteral("name")].toString() == folderName) {
                QStringList apps = f[QStringLiteral("apps")].toStringList();
                apps.removeAll(appName);
                f[QStringLiteral("apps")] = apps;
                m_folderDefs[i] = f;
                saveFolders();
                rebuildFolders();
                emit favoritesChanged();
                return;
            }
        }
    }

    Q_INVOKABLE void createFolder(const QString &folderName, const QString &firstApp) {
        const QString clean = folderName.trimmed();
        if (clean.isEmpty()) return;
        for (const auto &v : m_folderDefs) {
            if (v.toMap()[QStringLiteral("name")].toString().compare(clean, Qt::CaseInsensitive) == 0) return;
        }
        QVariantMap f;
        f[QStringLiteral("name")] = clean;
        f[QStringLiteral("apps")] = firstApp.isEmpty() ? QStringList{} : QStringList{firstApp};
        m_folderDefs.append(f);
        saveFolders();
        rebuildFolders();
        emit favoritesChanged();
    }

    Q_INVOKABLE void deleteFolder(const QString &folderName) {
        for (int i = 0; i < m_folderDefs.size(); ++i) {
            if (m_folderDefs[i].toMap()[QStringLiteral("name")].toString() == folderName) {
                m_folderDefs.removeAt(i);
                saveFolders();
                rebuildFolders();
                emit favoritesChanged();
                return;
            }
        }
    }

    // ===== FREE-GRID ONE UI LAYOUT ENGINE (layout.json) =====
    Q_INVOKABLE QVariantMap moveHomeItem(const QString &itemId, int page, int row, int col) {
        QVariantMap res;
        res[QStringLiteral("openedFolderId")] = QString();
        int srcIdx = -1;
        for (int i = 0; i < m_layoutItems.size(); ++i) {
            if (m_layoutItems[i].toMap()[QStringLiteral("id")].toString() == itemId) { srcIdx = i; break; }
        }
        if (srcIdx < 0) return res;
        auto src = m_layoutItems[srcIdx].toMap();
        page = qBound(0, page, qMax(0, m_homePages - 1));
        row = qBound(0, row, 5);
        col = qBound(0, col, 4);

        // Check if target cell is occupied by another item
        int dstIdx = -1;
        for (int i = 0; i < m_layoutItems.size(); ++i) {
            if (i == srcIdx) continue;
            auto it = m_layoutItems[i].toMap();
            if (it[QStringLiteral("page")].toInt() == page &&
                it[QStringLiteral("row")].toInt() == row &&
                it[QStringLiteral("col")].toInt() == col) {
                dstIdx = i;
                break;
            }
        }

        if (dstIdx >= 0) {
            auto dst = m_layoutItems[dstIdx].toMap();
            if (dst[QStringLiteral("type")].toString() == QStringLiteral("folder") &&
                src[QStringLiteral("type")].toString() == QStringLiteral("app")) {
                // Drag app onto folder -> add inside & auto-open folder!
                QStringList apps = dst[QStringLiteral("apps")].toStringList();
                const QString appName = src[QStringLiteral("name")].toString();
                if (!apps.contains(appName)) apps.append(appName);
                dst[QStringLiteral("apps")] = apps;
                m_layoutItems[dstIdx] = dst;
                m_layoutItems.removeAt(srcIdx);
                res[QStringLiteral("openedFolderId")] = dst[QStringLiteral("id")].toString();
            } else {
                // Swap cells cleanly
                dst[QStringLiteral("page")] = src[QStringLiteral("page")];
                dst[QStringLiteral("row")] = src[QStringLiteral("row")];
                dst[QStringLiteral("col")] = src[QStringLiteral("col")];
                src[QStringLiteral("page")] = page;
                src[QStringLiteral("row")] = row;
                src[QStringLiteral("col")] = col;
                m_layoutItems[srcIdx] = src;
                m_layoutItems[dstIdx] = dst;
            }
        } else {
            src[QStringLiteral("page")] = page;
            src[QStringLiteral("row")] = row;
            src[QStringLiteral("col")] = col;
            m_layoutItems[srcIdx] = src;
        }
        saveLayout();
        rebuildLayout();
        emit layoutChanged();
        return res;
    }

    Q_INVOKABLE QVariantMap dropAppOnGrid(const QString &appName, int page, int row, int col,
                                          const QString &fromFolderId, int fromDockSlot) {
        QVariantMap res;
        res[QStringLiteral("openedFolderId")] = QString();
        page = qBound(0, page, qMax(0, m_homePages - 1));
        row = qBound(0, row, 5);
        col = qBound(0, col, 4);

        // Remove from source folder if dragged out of a folder
        if (!fromFolderId.isEmpty()) {
            for (int i = 0; i < m_layoutItems.size(); ++i) {
                auto f = m_layoutItems[i].toMap();
                if (f[QStringLiteral("id")].toString() == fromFolderId) {
                    QStringList apps = f[QStringLiteral("apps")].toStringList();
                    apps.removeAll(appName);
                    if (apps.isEmpty()) m_layoutItems.removeAt(i);
                    else { f[QStringLiteral("apps")] = apps; m_layoutItems[i] = f; }
                    break;
                }
            }
        }

        // Clear source dock slot if dragged out of dock
        if (fromDockSlot >= 0 && fromDockSlot < m_dockDefs.size()) {
            m_dockDefs[fromDockSlot] = QString();
        }

        // Check if target cell is a folder -> merge inside
        for (int i = 0; i < m_layoutItems.size(); ++i) {
            auto it = m_layoutItems[i].toMap();
            if (it[QStringLiteral("page")].toInt() == page &&
                it[QStringLiteral("row")].toInt() == row &&
                it[QStringLiteral("col")].toInt() == col) {
                if (it[QStringLiteral("type")].toString() == QStringLiteral("folder")) {
                    QStringList apps = it[QStringLiteral("apps")].toStringList();
                    if (!apps.contains(appName)) apps.append(appName);
                    it[QStringLiteral("apps")] = apps;
                    m_layoutItems[i] = it;
                    res[QStringLiteral("openedFolderId")] = it[QStringLiteral("id")].toString();
                    saveLayout(); rebuildLayout(); emit layoutChanged();
                    return res;
                }
                // Occupied by app -> find nearest free cell on this page
                bool placed = false;
                for (int r = 0; r < 6 && !placed; ++r) {
                    for (int c = 0; c < 5 && !placed; ++c) {
                        if (!cellOccupied(page, r, c)) { row = r; col = c; placed = true; }
                    }
                }
                break;
            }
        }

        QVariantMap item;
        item[QStringLiteral("id")] = newLayoutId();
        item[QStringLiteral("type")] = QStringLiteral("app");
        item[QStringLiteral("name")] = appName;
        item[QStringLiteral("page")] = page;
        item[QStringLiteral("row")] = row;
        item[QStringLiteral("col")] = col;
        m_layoutItems.append(item);
        saveLayout();
        rebuildLayout();
        emit layoutChanged();
        return res;
    }

    Q_INVOKABLE void dropAppOnDock(const QString &appName, int slot,
                                   const QString &fromHomeId, const QString &fromFolderId) {
        if (slot < 0 || slot >= 5) return;
        while (m_dockDefs.size() < 5) m_dockDefs.append(QString());

        const QString displaced = m_dockDefs[slot];
        m_dockDefs[slot] = appName;

        if (!fromHomeId.isEmpty()) {
            for (int i = 0; i < m_layoutItems.size(); ++i) {
                if (m_layoutItems[i].toMap()[QStringLiteral("id")].toString() == fromHomeId) {
                    if (!displaced.isEmpty() && displaced != appName) {
                        auto it = m_layoutItems[i].toMap();
                        it[QStringLiteral("name")] = displaced;
                        m_layoutItems[i] = it;
                    } else {
                        m_layoutItems.removeAt(i);
                    }
                    break;
                }
            }
        }
        if (!fromFolderId.isEmpty()) {
            for (int i = 0; i < m_layoutItems.size(); ++i) {
                auto f = m_layoutItems[i].toMap();
                if (f[QStringLiteral("id")].toString() == fromFolderId) {
                    QStringList apps = f[QStringLiteral("apps")].toStringList();
                    apps.removeAll(appName);
                    if (apps.isEmpty()) m_layoutItems.removeAt(i);
                    else { f[QStringLiteral("apps")] = apps; m_layoutItems[i] = f; }
                    break;
                }
            }
        }
        saveLayout();
        rebuildLayout();
        emit layoutChanged();
    }

    Q_INVOKABLE void removeHomeItem(const QString &itemId) {
        for (int i = 0; i < m_layoutItems.size(); ++i) {
            if (m_layoutItems[i].toMap()[QStringLiteral("id")].toString() == itemId) {
                m_layoutItems.removeAt(i);
                saveLayout(); rebuildLayout(); emit layoutChanged();
                return;
            }
        }
    }

    Q_INVOKABLE void renameFolder(const QString &folderId, const QString &newName) {
        for (int i = 0; i < m_layoutItems.size(); ++i) {
            auto f = m_layoutItems[i].toMap();
            if (f[QStringLiteral("id")].toString() == folderId) {
                f[QStringLiteral("name")] = newName.trimmed();
                m_layoutItems[i] = f;
                saveLayout(); rebuildLayout(); emit layoutChanged();
                return;
            }
        }
    }

    Q_INVOKABLE void setFolderColor(const QString &folderId, const QString &hex) {
        for (int i = 0; i < m_layoutItems.size(); ++i) {
            auto f = m_layoutItems[i].toMap();
            if (f[QStringLiteral("id")].toString() == folderId) {
                f[QStringLiteral("color")] = hex;
                m_layoutItems[i] = f;
                saveLayout(); rebuildLayout(); emit layoutChanged();
                return;
            }
        }
    }

    Q_INVOKABLE void addAppToFolderById(const QString &folderId, const QString &appName) {
        for (int i = 0; i < m_layoutItems.size(); ++i) {
            auto f = m_layoutItems[i].toMap();
            if (f[QStringLiteral("id")].toString() == folderId) {
                QStringList apps = f[QStringLiteral("apps")].toStringList();
                if (!apps.contains(appName)) apps.append(appName);
                f[QStringLiteral("apps")] = apps;
                m_layoutItems[i] = f;
                saveLayout(); rebuildLayout(); emit layoutChanged();
                return;
            }
        }
    }

    Q_INVOKABLE void removeAppFromFolderById(const QString &folderId, const QString &appName) {
        for (int i = 0; i < m_layoutItems.size(); ++i) {
            auto f = m_layoutItems[i].toMap();
            if (f[QStringLiteral("id")].toString() == folderId) {
                QStringList apps = f[QStringLiteral("apps")].toStringList();
                apps.removeAll(appName);
                f[QStringLiteral("apps")] = apps;
                m_layoutItems[i] = f;
                saveLayout(); rebuildLayout(); emit layoutChanged();
                return;
            }
        }
    }

    Q_INVOKABLE void addHomePage() {
        m_homePages = qMin(5, m_homePages + 1);
        saveLayout();
        emit layoutChanged();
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
    void tasksChanged();
    void diagChanged();
    void layoutChanged();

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
        if (!st.isEmpty()) {
            m_batteryStatus = st;
            m_charging = (st == QStringLiteral("Charging"));
        }
        bool vok = false;
        long long uv = readSys(QStringLiteral("/sys/class/power_supply/qcom-battery/voltage_now")).toLongLong(&vok);
        if (vok && uv > 0) m_batteryVoltage = uv / 1000000.0;

        bool tok = false;
        int btemp = readSys(QStringLiteral("/sys/class/power_supply/qcom-battery/temp")).toInt(&tok);
        if (tok && btemp > 0) m_batteryTempC = btemp / 10;

        QString gov = readSys(QStringLiteral("/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor"));
        if (!gov.isEmpty()) m_cpuGovernor = gov;

        bool fok = false;
        long long khz = readSys(QStringLiteral("/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq")).toLongLong(&fok);
        if (fok && khz > 0) m_cpuFreqText = QStringLiteral("%1 GHz").arg(khz / 1000000.0, 0, 'f', 2);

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
            long long total = 0, avail = 0, swapTotal = 0, swapFree = 0;
            const QList<QByteArray> lines = mi.readAll().split('\n');
            for (const QByteArray &bl : lines) {
                QString l = QString::fromUtf8(bl);
                if (l.startsWith(QStringLiteral("MemTotal:"))) total = l.simplified().split(u' ').value(1).toLongLong();
                else if (l.startsWith(QStringLiteral("MemAvailable:"))) avail = l.simplified().split(u' ').value(1).toLongLong();
                else if (l.startsWith(QStringLiteral("SwapTotal:"))) swapTotal = l.simplified().split(u' ').value(1).toLongLong();
                else if (l.startsWith(QStringLiteral("SwapFree:"))) swapFree = l.simplified().split(u' ').value(1).toLongLong();
            }
            if (total > 0) {
                m_ramPct = int((total - avail) * 100 / total);
                const double usedGb = (total - avail) / (1024.0 * 1024.0);
                const double totalGb = total / (1024.0 * 1024.0);
                m_ramText = QStringLiteral("%1 GB / %2 GB").arg(usedGb, 0, 'f', 1).arg(totalGb, 0, 'f', 1);
            }
            if (swapTotal > 0) {
                const double sUsed = (swapTotal - swapFree) / (1024.0 * 1024.0);
                const double sTot = swapTotal / (1024.0 * 1024.0);
                m_swapText = QStringLiteral("%1 GB / %2 GB").arg(sUsed, 0, 'f', 1).arg(sTot, 0, 'f', 1);
            } else {
                m_swapText = QStringLiteral("Inactive");
            }
        }

        // Update RSS memory (MB) for tracked tasks
        bool tasksDirty = false;
        for (int i = 0; i < m_recentTasks.size(); ++i) {
            auto t = m_recentTasks[i].toMap();
            const qint64 pid = t[QStringLiteral("pid")].toLongLong();
            if (pid > 1) {
                QFile sf(QStringLiteral("/proc/%1/status").arg(pid));
                if (sf.open(QIODevice::ReadOnly | QIODevice::Text)) {
                    const QList<QByteArray> sl = sf.readAll().split('\n');
                    for (const QByteArray &bl : sl) {
                        if (bl.startsWith("VmRSS:")) {
                            const int mb = QString::fromUtf8(bl).simplified().split(u' ').value(1).toInt() / 1024;
                            if (t[QStringLiteral("memMb")].toInt() != mb) {
                                t[QStringLiteral("memMb")] = mb;
                                m_recentTasks[i] = t;
                                tasksDirty = true;
                            }
                            break;
                        }
                    }
                }
            }
        }
        if (tasksDirty) emit tasksChanged();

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

        // Volume % & mute state
        QProcess vp;
        vp.start(QStringLiteral("wpctl"), {QStringLiteral("get-volume"), QStringLiteral("@DEFAULT_AUDIO_SINK@")});
        if (vp.waitForFinished(300)) {
            QString out = QString::fromUtf8(vp.readAllStandardOutput()).trimmed();
            auto m = QRegularExpression(QStringLiteral("([0-9]+\\.[0-9]+)")).match(out);
            if (m.hasMatch()) m_volume = qRound(m.captured(1).toDouble() * 100.0);
            m_audioMuted = out.contains(QStringLiteral("[MUTED]"));
            if (m_audioMuted) m_ringerMode = QStringLiteral("mute");
            else if (m_ringerMode == QStringLiteral("mute")) m_ringerMode = QStringLiteral("sound");
        }

        // Default sink label (lightweight check)
        if (++m_pollTick % 3 == 1) {
            QProcess sp;
            sp.start(QStringLiteral("/bin/sh"), {QStringLiteral("-c"),
                QStringLiteral("wpctl inspect @DEFAULT_AUDIO_SINK@ 2>/dev/null | grep -m1 'node.description' | cut -d'\"' -f2")});
            if (sp.waitForFinished(300)) {
                QString sink = QString::fromUtf8(sp.readAllStandardOutput()).trimmed();
                if (!sink.isEmpty()) m_audioSink = sink;
            }
            QProcess wp;
            wp.start(QStringLiteral("/bin/sh"), {QStringLiteral("-c"),
                QStringLiteral("nmcli -t -f active,ssid dev wifi 2>/dev/null | grep '^yes:' | head -n1 | cut -d: -f2-")});
            if (wp.waitForFinished(400)) {
                m_wifiSsid = QString::fromUtf8(wp.readAllStandardOutput()).trimmed();
            }
            QProcess ip;
            ip.start(QStringLiteral("hostname"), {QStringLiteral("-I")});
            if (ip.waitForFinished(250)) {
                const QString first = QString::fromUtf8(ip.readAllStandardOutput()).trimmed().split(u' ').value(0);
                m_wifiIp = first;
            }
            QProcess btp;
            btp.start(QStringLiteral("bluetoothctl"), {QStringLiteral("devices"), QStringLiteral("Paired")});
            if (btp.waitForFinished(350)) {
                QVariantList devs;
                for (const QByteArray &bl : btp.readAllStandardOutput().split('\n')) {
                    QString line = QString::fromUtf8(bl).trimmed();
                    if (!line.startsWith(QStringLiteral("Device "))) continue;
                    QString rest = line.mid(7);
                    QString mac = rest.section(u' ', 0, 0);
                    QString name = rest.section(u' ', 1);
                    if (!name.isEmpty()) {
                        QVariantMap dm;
                        dm[QStringLiteral("mac")] = mac;
                        dm[QStringLiteral("name")] = name;
                        devs.append(dm);
                    }
                }
                m_btDevices = devs;
            }
            QProcess sshp;
            sshp.start(QStringLiteral("systemctl"), {QStringLiteral("is-active"), QStringLiteral("ssh")});
            if (sshp.waitForFinished(250)) {
                m_sshActive = (QString::fromUtf8(sshp.readAllStandardOutput()).trimmed() == QStringLiteral("active"));
            }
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
            m_rootDevice = QString::fromUtf8(rootStorage.device());
            m_fsType = QString::fromUtf8(rootStorage.fileSystemType());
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
        rebuildLayout();
        emit appsChanged();
        emit favoritesChanged();
        emit layoutChanged();
    }

    QString foldersPath() const {
        QString dir = QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/v60-shell");
        QDir().mkpath(dir);
        return dir + QStringLiteral("/folders.json");
    }

    void loadFolders() {
        m_folderDefs.clear();
        QFile f(foldersPath());
        if (f.open(QIODevice::ReadOnly)) {
            const auto arr = QJsonDocument::fromJson(f.readAll()).array();
            for (const auto &v : arr) {
                const auto o = v.toObject();
                QVariantMap m;
                m[QStringLiteral("name")] = o[QStringLiteral("name")].toString();
                QStringList apps;
                for (const auto &a : o[QStringLiteral("apps")].toArray()) apps.append(a.toString());
                m[QStringLiteral("apps")] = apps;
                if (!m[QStringLiteral("name")].toString().isEmpty()) m_folderDefs.append(m);
            }
            f.close();
        }
    }

    void saveFolders() {
        QJsonArray arr;
        for (const auto &v : m_folderDefs) {
            const auto m = v.toMap();
            QJsonObject o;
            o[QStringLiteral("name")] = m[QStringLiteral("name")].toString();
            QJsonArray apps;
            for (const QString &a : m[QStringLiteral("apps")].toStringList()) apps.append(a);
            o[QStringLiteral("apps")] = apps;
            arr.append(o);
        }
        QFile f(foldersPath());
        if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
            f.write(QJsonDocument(arr).toJson());
        }
    }

    void rebuildFolders() {
        if (m_folderDefs.isEmpty()) {
            // Seed default real folders on first run and save them so user can edit/delete freely
            auto seedByKw = [this](const QString &title, const QStringList &kws) {
                QStringList names;
                for (const QVariant &v : m_apps) {
                    const QString nm = v.toMap()[QStringLiteral("name")].toString();
                    for (const QString &kw : kws) {
                        if (nm.toLower().contains(kw) && !names.contains(nm)) { names.append(nm); break; }
                    }
                }
                if (!names.isEmpty()) {
                    QVariantMap f;
                    f[QStringLiteral("name")] = title;
                    f[QStringLiteral("apps")] = names;
                    m_folderDefs.append(f);
                }
            };
            seedByKw(QStringLiteral("Juegos"), {QStringLiteral("steam"), QStringLiteral("sekiro"), QStringLiteral("game"), QStringLiteral("lutris")});
            seedByKw(QStringLiteral("V60"), {QStringLiteral("v60"), QStringLiteral("fsr"), QStringLiteral("mouse"), QStringLiteral("hub")});
            saveFolders();
        }

        QVariantList out;
        for (const auto &fv : m_folderDefs) {
            const auto fm = fv.toMap();
            QVariantList resolved;
            for (const QString &appName : fm[QStringLiteral("apps")].toStringList()) {
                for (const QVariant &av : m_apps) {
                    if (av.toMap()[QStringLiteral("name")].toString() == appName) {
                        resolved.append(av);
                        break;
                    }
                }
            }
            QVariantMap entry;
            entry[QStringLiteral("name")] = fm[QStringLiteral("name")].toString();
            entry[QStringLiteral("apps")] = resolved;
            out.append(entry);
        }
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
    QString m_ramText = QStringLiteral("-- / --");
    QVariantList m_recentTasks;
    int m_brightness = 60;
    int m_volume = 50;
    bool m_audioMuted = false;
    QString m_ringerMode = QStringLiteral("sound");
    QString m_audioSink = QStringLiteral("3.5mm Hi-Fi Jack (ES9218P)");
    bool m_wifiEnabled = true;
    QString m_wifiSsid;
    QString m_wifiIp;
    bool m_btEnabled = true;
    QVariantList m_btDevices;
    QString m_swapText = QStringLiteral("--");
    QString m_rootDevice = QStringLiteral("/dev/root");
    QString m_fsType = QStringLiteral("ext4");
    QString m_diagLog = QStringLiteral("Toca 'Refresh' para leer logs reales del kernel.");
    bool m_sshActive = true;
    int m_aptUpdates = 0;
    bool m_torchOn = false;
    QString m_cpuGovernor = QStringLiteral("schedutil");
    QString m_cpuFreqText = QStringLiteral("-- GHz");
    QString m_batteryStatus = QStringLiteral("Discharging");
    double m_batteryVoltage = 0.0;
    int m_batteryTempC = 0;
    int m_pollTick = 0;
    bool m_locked = false;
    QString m_wallpaper;
    QString m_accentColor = QStringLiteral("#4C8DFF");
    bool m_darkMode = true;
    QVariantList m_wallpapers;
    QVariantList m_widgets;
    QStringList m_favorites;
    QVariantList m_favoriteApps;
    QString layoutPath() const {
        QString dir = QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/v60-shell");
        QDir().mkpath(dir);
        return dir + QStringLiteral("/layout.json");
    }

    QString newLayoutId() {
        return QStringLiteral("it_%1").arg(++m_layoutSeq);
    }

    bool cellOccupied(int page, int row, int col) const {
        for (const auto &v : m_layoutItems) {
            const auto m = v.toMap();
            if (m[QStringLiteral("page")].toInt() == page &&
                m[QStringLiteral("row")].toInt() == row &&
                m[QStringLiteral("col")].toInt() == col) return true;
        }
        return false;
    }

    void loadLayout() {
        m_layoutItems.clear();
        m_dockDefs.clear();
        QFile f(layoutPath());
        if (f.open(QIODevice::ReadOnly)) {
            const auto obj = QJsonDocument::fromJson(f.readAll()).object();
            m_homePages = qMax(1, obj[QStringLiteral("pages")].toInt(2));
            for (const auto &v : obj[QStringLiteral("items")].toArray()) {
                const auto o = v.toObject();
                QVariantMap m;
                m[QStringLiteral("id")] = o[QStringLiteral("id")].toString();
                m[QStringLiteral("type")] = o[QStringLiteral("type")].toString();
                m[QStringLiteral("name")] = o[QStringLiteral("name")].toString();
                m[QStringLiteral("color")] = o[QStringLiteral("color")].toString(QStringLiteral("#232936"));
                m[QStringLiteral("page")] = o[QStringLiteral("page")].toInt(0);
                m[QStringLiteral("row")] = o[QStringLiteral("row")].toInt(0);
                m[QStringLiteral("col")] = o[QStringLiteral("col")].toInt(0);
                if (m[QStringLiteral("type")].toString() == QStringLiteral("folder")) {
                    QStringList apps;
                    for (const auto &a : o[QStringLiteral("apps")].toArray()) apps.append(a.toString());
                    m[QStringLiteral("apps")] = apps;
                }
                const QString idStr = m[QStringLiteral("id")].toString();
                if (idStr.startsWith(QStringLiteral("it_"))) {
                    m_layoutSeq = qMax(m_layoutSeq, idStr.mid(3).toInt());
                }
                m_layoutItems.append(m);
            }
            for (const auto &d : obj[QStringLiteral("dock")].toArray()) m_dockDefs.append(d.toString());
            f.close();
        }
    }

    void saveLayout() {
        QJsonObject obj;
        obj[QStringLiteral("pages")] = m_homePages;
        QJsonArray items;
        for (const auto &v : m_layoutItems) {
            const auto m = v.toMap();
            QJsonObject o;
            o[QStringLiteral("id")] = m[QStringLiteral("id")].toString();
            o[QStringLiteral("type")] = m[QStringLiteral("type")].toString();
            o[QStringLiteral("name")] = m[QStringLiteral("name")].toString();
            o[QStringLiteral("page")] = m[QStringLiteral("page")].toInt();
            o[QStringLiteral("row")] = m[QStringLiteral("row")].toInt();
            o[QStringLiteral("col")] = m[QStringLiteral("col")].toInt();
            if (m[QStringLiteral("type")].toString() == QStringLiteral("folder")) {
                const QString colHex = m[QStringLiteral("color")].toString();
                o[QStringLiteral("color")] = colHex.isEmpty() ? QStringLiteral("#232936") : colHex;
                QJsonArray apps;
                for (const QString &a : m[QStringLiteral("apps")].toStringList()) apps.append(a);
                o[QStringLiteral("apps")] = apps;
            }
            items.append(o);
        }
        obj[QStringLiteral("items")] = items;
        QJsonArray dock;
        for (const QString &d : m_dockDefs) dock.append(d);
        obj[QStringLiteral("dock")] = dock;
        QFile f(layoutPath());
        if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
            f.write(QJsonDocument(obj).toJson());
        }
    }

    QVariantMap findAppByName(const QString &name) const {
        if (name.isEmpty()) return {};
        for (const auto &v : m_apps) {
            const auto m = v.toMap();
            if (m[QStringLiteral("name")].toString() == name) return m;
        }
        return {};
    }

    void rebuildLayout() {
        // First boot seed from existing folders + favorites + dock keywords
        if (m_layoutItems.isEmpty() && !m_apps.isEmpty()) {
            m_homePages = 2;
            int col = 0;
            for (const auto &fv : m_folderDefs) {
                const auto fm = fv.toMap();
                QVariantMap f;
                f[QStringLiteral("id")] = newLayoutId();
                f[QStringLiteral("type")] = QStringLiteral("folder");
                f[QStringLiteral("name")] = fm[QStringLiteral("name")].toString();
                f[QStringLiteral("color")] = QStringLiteral("#232936");
                f[QStringLiteral("page")] = 0;
                f[QStringLiteral("row")] = 3;
                f[QStringLiteral("col")] = qMin(4, col++);
                f[QStringLiteral("apps")] = fm[QStringLiteral("apps")].toStringList();
                m_layoutItems.append(f);
            }
            int r = 4, c = 0;
            for (const QString &fav : m_favorites) {
                QVariantMap a;
                a[QStringLiteral("id")] = newLayoutId();
                a[QStringLiteral("type")] = QStringLiteral("app");
                a[QStringLiteral("name")] = fav;
                a[QStringLiteral("page")] = 0;
                a[QStringLiteral("row")] = r;
                a[QStringLiteral("col")] = c++;
                if (c >= 5) { c = 0; r = qMin(5, r + 1); }
                m_layoutItems.append(a);
            }
            // Seed 5 dock slots from real installed apps
            m_dockDefs.clear();
            const QStringList dockKeys = {QStringLiteral("brave"), QStringLiteral("chromium"), QStringLiteral("spacebar"), QStringLiteral("terminal"), QStringLiteral("camera")};
            for (const QString &kw : dockKeys) {
                QString found;
                for (const auto &v : m_apps) {
                    const QString nm = v.toMap()[QStringLiteral("name")].toString();
                    if (nm.toLower().contains(kw) && !m_dockDefs.contains(nm)) { found = nm; break; }
                }
                m_dockDefs.append(found);
            }
            saveLayout();
        }
        while (m_dockDefs.size() < 5) m_dockDefs.append(QString());

        QVariantList resolvedItems;
        for (const auto &v : m_layoutItems) {
            auto m = v.toMap();
            if (m[QStringLiteral("type")].toString() == QStringLiteral("app")) {
                auto app = findAppByName(m[QStringLiteral("name")].toString());
                if (app.isEmpty()) continue;
                m[QStringLiteral("icon")] = app[QStringLiteral("icon")];
                m[QStringLiteral("exec")] = app[QStringLiteral("exec")];
                m[QStringLiteral("letter")] = app[QStringLiteral("letter")];
            } else {
                QVariantList sub;
                for (const QString &an : m[QStringLiteral("apps")].toStringList()) {
                    auto app = findAppByName(an);
                    if (!app.isEmpty()) sub.append(app);
                }
                m[QStringLiteral("appsResolved")] = sub;
            }
            resolvedItems.append(m);
        }
        m_homeItems = resolvedItems;

        QVariantList resolvedDock;
        for (int i = 0; i < 5; ++i) {
            QVariantMap dm;
            dm[QStringLiteral("slot")] = i;
            const QString nm = m_dockDefs.value(i);
            auto app = findAppByName(nm);
            dm[QStringLiteral("name")] = app.isEmpty() ? QString() : nm;
            dm[QStringLiteral("icon")] = app[QStringLiteral("icon")];
            dm[QStringLiteral("exec")] = app[QStringLiteral("exec")];
            dm[QStringLiteral("letter")] = app[QStringLiteral("letter")];
            resolvedDock.append(dm);
        }
        m_dockItems = resolvedDock;
    }

    QVariantList m_folderDefs;
    QVariantList m_homeItems;
    QVariantList m_dockItems;
    QVariantList m_layoutItems;
    QStringList m_dockDefs;
    int m_homePages = 2;
    int m_layoutSeq = 0;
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
