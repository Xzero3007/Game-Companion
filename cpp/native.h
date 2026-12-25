// The overlay's native side. Every part of the overlay (the bar, the player
// row, each panel, each video) is a small window of its own on KDE's
// overlay layer, just as big as the part: placed by its distance from the
// screen's top left corner, so nothing covers the rest of the screen and a
// video redraws only its own area. Exposed to QML as `nativeWindow`.
#pragma once

#include <QtCore/QObject>
#include <QtCore/QRectF>
#include <QtCore/QString>
#include <QtCore/QVariantList>
#include <cstdint>

#include <QtQuick/QQuickItem>
class QQuickWindow;
class QScreen;
class HdrTest;

class NativeWindow : public QObject
{
    Q_OBJECT
    /// Whether the parts are on KDE's overlay layer (above fullscreen games).
    Q_PROPERTY(bool layerShell READ layerShell CONSTANT)
    /// GC_DEMO for screenshots: "unlocked", "settings", comma-separated.
    Q_PROPERTY(QString demo READ demo CONSTANT)
    /// GC_TEST_VIDEO for checking the video's drawing: a local file (an
    /// absolute path) that the Twitch window plays at start.
    Q_PROPERTY(QString testVideo READ testVideo CONSTANT)
    /// The screen the overlay is on, in its own pixels.
    Q_PROPERTY(int screenWidth READ screenWidth NOTIFY screenChanged)
    Q_PROPERTY(int screenHeight READ screenHeight NOTIFY screenChanged)
    /// The screen's name (its connector, e.g. "DP-2").
    Q_PROPERTY(QString screenName READ screenName NOTIFY screenChanged)
    /// The screens to choose from, JSON: [{"id", "name"}] (Settings).
    Q_PROPERTY(QString screenList READ screenList NOTIFY screenChanged)
    /// GC_SCREENSHOT is set: the parts go into one window (`shotScene`, a
    /// screen-sized item) instead of their own, to be grabbed whole.
    Q_PROPERTY(bool screenshotMode READ screenshotMode CONSTANT)
    /// Alt is held down, as far as a part of the overlay hears of it: it has
    /// the keyboard once clicked into, and the pointer brings the state too.
    Q_PROPERTY(bool alt READ alt NOTIFY altChanged)
    Q_PROPERTY(QQuickItem *shotScene READ shotScene WRITE setShotScene NOTIFY shotSceneChanged)

public:
    explicit NativeWindow(QObject *parent = nullptr);

    bool layerShell() const { return m_layerShell; }
    QString demo() const { return m_demo; }
    QString testVideo() const { return m_testVideo; }
    int screenWidth() const;
    int screenHeight() const;
    QString screenName() const;
    QString screenList() const;
    /// The screen the user picked by name ("" = KDE's primary screen).
    Q_INVOKABLE void setPreferredScreen(const QString &name);
    // Puts text on the clipboard (Settings' "Copy log").
    Q_INVOKABLE void copyText(const QString &text);
    // The clipboard's text, or its picture written to `file` as PNG: read
    // only when a button asks for it. On Wayland only the surface with the
    // keyboard may read it, so it is empty while the overlay is locked.
    Q_INVOKABLE QString clipboardText() const;
    Q_INVOKABLE bool saveClipboardPicture(const QString &file) const;

    /// Makes a part's window an overlay surface (before it is first shown).
    Q_INVOKABLE void attach(QQuickWindow *window);
    /// Puts a part's window at `area` (screen pixels) and gives it that size.
    Q_INVOKABLE void place(QQuickWindow *window, const QRectF &area);
    /// Where a part's window takes clicks (its own coordinates): `all` for
    /// everywhere, else only `rects` (none: clicks go through to the game).
    Q_INVOKABLE void setInput(QQuickWindow *window, bool all, const QVariantList &rects);
    /// Whether a part may take the keyboard (only while unlocked). It takes
    /// it only once it is clicked into: KWin hands the keyboard (and with
    /// it the game's mouse) to an overlay surface the moment that surface
    /// accepts keys, so a part that opens by itself, or the unlock, must
    /// never make it accept them.
    Q_INVOKABLE void setKeyboard(QQuickWindow *window, bool wanted);

    /// HDR feasibility test: PQ patches on a subsurface under `window` at
    /// `area` (its own coordinates). Returns the findings, one per line.
    Q_INVOKABLE QString hdrTest(QQuickWindow *window, const QRectF &area);
    Q_INVOKABLE void hdrTestOff();
    /// The patches' brightness in nits, left to right.
    Q_INVOKABLE QVariantList hdrNits() const;

    bool eventFilter(QObject *watched, QEvent *event) override;

    /// For screenshots: every part shown, as on the screen.
    bool screenshot(const QString &file) const;
    bool screenshotMode() const { return m_screenshotMode; }
    QQuickItem *shotScene() const { return m_shotScene; }
    void setShotScene(QQuickItem *scene);
    bool alt() const { return m_alt; }

signals:
    void screenChanged();
    void shotSceneChanged();
    void altChanged();
    /// The app ends without Qt's own way out (the Wayland connection
    /// broke): stores write what waits to be written.
    void ending();

private:
    QScreen *screen() const;
    void setAlt(bool on);
    /// Gives the layer surface keyboard on demand, or none.
    void applyKeyboard(QQuickWindow *window, bool on);
    /// KDE's primary screen, by its connector name, from KWin's own output
    /// settings ("" when unknown).
    QString kdePrimary() const;
    void screensChanged();
    QString m_preferred;
    QString m_kdePrimary;
    QScreen *m_watched = nullptr;
    bool m_layerShell = false;
    bool m_alt = false;
    HdrTest *m_hdrTest = nullptr;
    QString m_demo;
    QString m_testVideo;
    bool m_screenshotMode = false;
    QQuickItem *m_shotScene = nullptr;
};

int32_t gc_run();
void gc_quit();
