#include "snow_shot/app/edition.h"
#include "snow_shot/app/editionfeatures.h"
#include "snow_shot/presentation/globalactiontraits.h"
#include "snow_shot/presentation/screenshotcapturecommands.h"
#include "snow_shot/presentation/screenshotcapturestate.h"
#include "snow_shot/presentation/screenshotdisplaysession.h"
#include "snow_shot/presentation/screenshotgeometry.h"
#include "snow_shot/presentation/screenshotintelligentselectionmodel.h"
#include "snow_shot/presentation/screenshotinteractionstate.h"
#include "snow_shot/presentation/screenshotoverlayshortcutcontroller.h"
#include "snow_shot/presentation/screenshotselectionmodel.h"
#include "snow_shot/presentation/windowshortcutmanager.h"
#include "snow_shot/presentation/settings/settingscatalog.h"
#include "snow_shot/presentation/settings/settingssearchindex.h"
#include "snow_shot/storage/applicationstorage.h"
#include "snow_shot/storage/configurationstore.h"
#include "snow_shot/storage/settingsadapters.h"
#include <QDir>
#include <QScopeGuard>
#include <QUuid>
#include "snow_shot/storage/configurationschema.h"

#include <QApplication>
#include <QWidget>
#include "physical_key_test_support.h"
#include <QJsonArray>
#include <algorithm>
#include <cstdlib>
#include <QDebug>

namespace {
void require(bool condition, const char* message) {
    if (!condition) {
        qCritical("%s", message);
        std::exit(EXIT_FAILURE);
    }
}

void testRegionDrafts(ScreenshotRegionType type) {
    ScreenshotCaptureState capture;
    ScreenshotDisplaySession displays;
    CapturedDisplayModel display;
    display.canvasRect = QRect(0, 0, 300, 300);
    display.physicalRect = display.canvasRect;
    display.logicalRect = display.canvasRect;
    display.imageSourceCanvasRect = display.canvasRect;
    display.image = QImage(display.canvasRect.size(), QImage::Format_RGB32);
    display.image.fill(Qt::black);
    display.active = true;
    displays.appendDisplay(display);
    ScreenshotGeometryMapper mapper;
    mapper.rebuild(displays);
    ScreenshotInteractionState interaction;
    interaction.enterOverlayVisible(false);
    ScreenshotSelectionModel selection;
    selection.setRegionType(type);
    ScreenshotIntelligentSelectionModel intelligent;
    int toolbarShows = 0;
    ScreenshotOverlayInputActions actions;
    actions.showToolbar = [&] { ++toolbarShows; };
    ScreenshotOverlayInputHandler input(
        {capture, interaction, selection, intelligent, mapper, displays, actions});
    const auto click = [&](QPointF point) {
        input.handleMousePress(nullptr, point);
        input.handleMouseRelease(nullptr, point);
    };
    const auto start = [&] {
        click({30, 30});
        click({170, 30});
        require(selection.constructionActive(), "Two clicks must start a draft");
    };
    const auto rightClick = [&] {
        require(input.handleRightClick(nullptr, {260, 260}) ==
                    ScreenshotOverlayRightClickResult::Handled,
                "Draft must consume right-click");
    };
    const auto checkCancelled = [&](const char* message) {
        require(!selection.constructionActive() && !selection.hasPixelSelection() &&
                    interaction.selecting() && toolbarShows == 0,
                message);
    };
    start();
    rightClick();
    checkCancelled("Right-click must cancel a two-point draft");
    start();
    click({220, 30});
    rightClick();
    checkCancelled("Right-click must cancel a collinear draft");

    const QPointF last(100, 170);
    start();
    click(last);
    QWidget window;
    window.setAttribute(Qt::WA_DontShowOnScreen);
    window.show();
    snow_shot::presentation::WindowShortcutManager manager;
    manager.addScopeWindow(&window);
    ScreenshotOverlayShortcutController shortcuts(manager, input, interaction, intelligent, actions);
    for (auto eventType : {QEvent::ShortcutOverride, QEvent::KeyPress, QEvent::KeyRelease}) {
        PhysicalKeyEvent escape(eventType, Qt::Key_Escape, Qt::NoModifier);
        escape.ignore();
        QApplication::sendEvent(&window, &escape);
    }
    checkCancelled("Escape must cancel even a valid draft");

    const auto checkConfirmed = [&](int expectedShows) {
        require(!selection.constructionActive() && interaction.movingSelection() &&
                    capture.sessionState == ScreenshotSessionState::Editing &&
                    selection.selectionRegion().contains(QPointF(100, 80)) &&
                    toolbarShows == expectedShows,
                "A valid outline must enter editing and show the toolbar once");
    };
    start();
    click(last);
    rightClick();
    checkConfirmed(1);
    const auto region = selection.selectionRegion();
    selection.clearSelection();
    interaction.enterOverlayVisible(false);
    start();
    click(last);
    require(input.handleRegionDoubleClick(nullptr, last), "Double-click must finish the draft");
    input.handleMouseRelease(nullptr, last);
    checkConfirmed(2);
    require(selection.selectionRegion() == region, "Right-click must preserve the clicked vertices");
}
} // namespace

int main(int argc, char** argv) {
    QApplication application(argc, argv);
    using namespace snow_shot::presentation::settings;
    using snow_shot::storage::ConfigurationSchema;
    static_assert(snow_shot::app::edition::isLite && !snow_shot::app::edition::history);
    const auto automatic = QStringLiteral("screenshot/auto_recognize_text");
    require(ConfigurationSchema::defaultValue(automatic) == QJsonValue(false),
            "Automatic OCR must be opt-in");
    require(ConfigurationSchema::normalize(automatic, true).value == QJsonValue(true),
            "Automatic OCR must be configurable");
    const auto history = QStringLiteral("capture_history/retention_mode");
    const auto pins = QStringLiteral("pinned_history/enabled");
    require(ConfigurationSchema::defaultValue(history) == QStringLiteral("disabled") &&
                ConfigurationSchema::normalize(history, QStringLiteral("full")).value ==
                    QStringLiteral("disabled"),
            "Existing history settings must not enable persistence");
    require(ConfigurationSchema::defaultValue(pins) == QJsonValue(false) &&
                ConfigurationSchema::normalize(pins, true).value == QJsonValue(false),
            "Existing pin settings must not enable persistence");

    const QDir build(QCoreApplication::applicationDirPath());
    const auto name = QStringLiteral("lite-settings-") + QUuid::createUuid().toString(QUuid::WithoutBraces);
    require(build.mkdir(name), "Cannot create isolated storage");
    QDir root(build.filePath(name));
    const auto cleanup = qScopeGuard([&] { require(root.removeRecursively(), "Cannot clean test storage"); });
    auto& storage = snow_shot::storage::ApplicationStorage::instance();
    snow_shot::storage::StorageInitializationOptions options;
    options.executableDirectory = root.path();
    options.appDataDirectory = root.path();
    options.isolateAuxiliaryStorage = true;
    const auto initialized = storage.initialize(options);
    require(initialized.success, qPrintable(initialized.error));
    testRegionDrafts(ScreenshotRegionType::Polyline);
    testRegionDrafts(ScreenshotRegionType::Curve);
    const snow_shot::storage::ScreenshotSettings settings;
    require(!settings.autoRecognizeText() && settings.setAutoRecognizeText(true) &&
                settings.autoRecognizeText(), "OCR setting must round trip");
    require(storage.flushNow().success, "Disabled history must not fail storage checkpoints");
    storage.shutdown();
    require(storage.initialize(options).success && settings.autoRecognizeText(),
            "OCR setting must survive restart");
    require(!storage.pinnedWindowPolicy().enabled, "Pin policy must stay disabled");
    using namespace snow_shot::presentation;
    using Sink = ScreenshotToolbarCommandSink;
    const auto bindings = snow_shot::storage::ScreenshotShortcutSettings().activeShortcuts();
    const auto checkEdit = [&](const QString& id, Sink::Action action, const QString& key) {
        const auto* command = captureCommandForAction(action);
        require(command && command->item == id && captureCommandForShortcut(id) == command &&
                    snow_shot::app::liteDrawingPositions().contains(QStringList{id}) &&
                    snow_shot::app::editionActionToolAvailable(id),
                "Lite toolbar and shortcut must share an available canvas edit command");
        const auto keys = bindings.value(id);
        require(std::ranges::any_of(keys, [&](const auto& binding) {
                    return binding.portableText == key;
                }), qPrintable(key));
    };
    checkEdit(QStringLiteral("undo"), &Sink::undoCanvasEdit, QStringLiteral("Ctrl+Z"));
    checkEdit(QStringLiteral("redo"), &Sink::redoCanvasEdit, QStringLiteral("Ctrl+Y"));
    checkEdit(QStringLiteral("redo"), &Sink::redoCanvasEdit, QStringLiteral("Ctrl+Shift+Z"));
    require(snow_shot::storage::DrawingShortcutSettings()
                .shortcuts(QStringLiteral("reset_canvas")).isEmpty(),
            "Redo must never reset the canvas");
    const auto reset = QStringLiteral("drawing_shortcuts/reset_canvas");
    const auto redo = QStringLiteral("screenshot_shortcuts/redo");
    const auto migrated = ConfigurationSchema::migrateLegacyValues(
        {{reset, QJsonArray{QStringLiteral("Ctrl+Shift+Z")}},
         {redo, QJsonArray{QStringLiteral("Ctrl+Y")}}});
    require(migrated.value(reset) == ConfigurationSchema::defaultValue(reset) &&
                migrated.value(redo) == ConfigurationSchema::defaultValue(redo),
            "Existing Lite defaults must move Ctrl+Shift+Z from Reset Canvas to Redo");
    storage.shutdown();
    require(!QDir(root.filePath(QStringLiteral("pinned_windows_v2"))).exists() &&
                !QDir(root.filePath(QStringLiteral("capture_history"))).exists(),
            "Lite must not create history repositories");

    const auto registry = buildBuiltInSettingsRegistry();
    const auto& catalog = registry.catalog();
    const auto errors = registry.validationErrors();
    require(errors.isEmpty(), qPrintable(errors.join(u'\n')));
    require(catalog.pages().size() == 5 && catalog.navigation().size() == 5,
            "Lite must expose five settings pages");
    require(!catalog.page(QStringLiteral("screenshot-history")) &&
                !catalog.page(QStringLiteral("account")) &&
                !catalog.page(QStringLiteral("screen-recording")),
            "Removed pages must not resolve");
    const SettingsSearchIndex index(registry);
    require(!index.search(QStringLiteral("Auto-recognize text after selection")).isEmpty(),
            "OCR toggle must be searchable");
    for (const auto& term : {QStringLiteral("recording"), QStringLiteral("history"),
                             QStringLiteral("cloud"), QStringLiteral("account")})
        require(index.search(term).isEmpty(), qPrintable(term));
    int toggles = 0;
    for (const auto& page : catalog.pages()) {
        for (const auto& section : page.sections) {
            require(!section.items.isEmpty(), "Empty settings section");
            for (const auto& item : section.items) {
                if (item.configurationKey == automatic)
                    ++toggles;
                require(!item.configurationKey.contains(u"history/") &&
                            !item.configurationKey.contains(u"recording/"),
                        "Hidden settings must not enter search");
            }
        }
    }
    require(toggles == 1, "Expected one automatic OCR toggle");
    static_assert(globalActionSupportedInBuild(GlobalShortcutAction::ScreenshotScrolling));
    const auto* scroll =
        captureCommandForPendingAction(ScreenshotController::CaptureAction::StartScrolling);
    require(scroll && scroll->item == u"scrolling-screenshot" &&
                snow_shot::app::editionActionToolAvailable(scroll->item) &&
                captureCommandForShortcut(u"scrolling_screenshot") == scroll &&
                captureCommandForAction(&Sink::startScrollingScreenshot) == scroll,
            "Scrolling selection, shortcut and toolbar must share the enabled Lite command");
    const auto* move = captureCommandForAction(&Sink::setMoveTool);
    require(move && snow_shot::app::editionActionToolAvailable(move->item),
            "Leaving scrolling must be able to restore Move before the next capture");
    require(!captureCommandForPendingAction(ScreenshotController::CaptureAction::StartVideo),
            "Scrolling must not enable recording");
    QStringList tray;
    for (const auto& group : builtInTrayCommandManifest().groups)
        for (const auto& option : group.options) {
            if (option.id == u"quick.screenshot-scrolling")
                require(option.kind == SettingsTrayMenuOptionKind::QuickAction &&
                            option.shortcutAction == GlobalShortcutAction::ScreenshotScrolling,
                        "Lite tray must dispatch the scrolling shortcut action");
            tray.append(option.id);
        }
    require(tray == QStringList{QStringLiteral("quick.screenshot"),
                                QStringLiteral("quick.screenshot-scrolling"),
                                QStringLiteral("tray.show-main-window"), QStringLiteral("tray.exit")},
            "Unexpected Lite tray commands");
    return 0;
}
