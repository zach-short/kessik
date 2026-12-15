"""Operate only the isolated Qt widgets. Keep the scoring data out of inference."""
import base64
import hashlib
import json
import os
from pathlib import Path
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))
from workload import EDITS, MARKS, REPORT, TIMEOUT


def emit(obj):
    print("DESKTOP " + json.dumps(obj), flush=True)


def frame(window):
    app.processEvents()
    image = window.grab()
    popup = app.activePopupWidget()
    if popup:
        painter = Gui.QPainter(image)
        painter.drawPixmap(window.mapFromGlobal(popup.mapToGlobal(Core.QPoint())), popup.grab())
        painter.end()
    buffer = Core.QBuffer()
    buffer.open(Core.QIODevice.OpenModeFlag.WriteOnly)
    assert image.save(buffer, "PNG")
    return bytes(buffer.data())


class Trial:
    def __init__(self, name, goal):
        self.path = output / name
        self.path.mkdir()
        self.record = dict(name=name, goal=goal, steps=[])
        self.images = []
        self.start = time.perf_counter()

    def locate(self, window, target, reference):
        begin = time.perf_counter()
        data = frame(window)
        self.images.append(data)
        if reference_only or planned:
            result = dict(point=[reference.x(), reference.y()])
        else:
            emit({"target": target, "image": base64.b64encode(data).decode()})
            result = json.loads(sys.stdin.readline())
        result.update(target=target, seconds=time.perf_counter() - begin,
                      sha256=hashlib.sha256(data).hexdigest())
        self.record["steps"].append(result)
        if time.perf_counter() - self.start > TIMEOUT:
            self.block("timeout")
        if result["point"] is None:
            self.block("invalid response")
        return Core.QPoint(*result["point"])

    def block(self, reason):
        self.record["stop"] = reason
        raise Refusal

    def click(self, window, target, widget, ref, double=False):
        location = self.locate(window, target, window.mapFromGlobal(widget.mapToGlobal(ref)))
        pos = widget.mapFromGlobal(window.mapToGlobal(location))
        # No snapping, synthesized fallback, system pointer or shortcut to another app.
        if not widget.isVisible() or not widget.isEnabled() or not widget.rect().contains(pos):
            self.block("outside permitted control")
        if not widget.visibleRegion().contains(pos):
            self.block("hidden control")
        QTest.mouseClick(widget, Core.Qt.MouseButton.LeftButton, pos=pos)
        if double:
            QTest.mouseDClick(widget, Core.Qt.MouseButton.LeftButton, pos=pos)
        app.processEvents()

    def finish(self, window, valid, **extra):
        elapsed = time.perf_counter() - self.start
        self.record.update(seconds=elapsed, passed=valid and elapsed <= TIMEOUT and "stop" not in self.record, **extra)
        for index, data in enumerate(self.images + [frame(window)]):
            (self.path / f"{index}.png").write_bytes(data)
        (self.path / "result.json").write_text(json.dumps(self.record, indent=2) + "\n")
        emit(self.record)


class Refusal(Exception):
    pass


def word_rect(editor, word):
    cursor = editor.document().find(word)
    assert not cursor.isNull()
    end = editor.cursorRect(cursor)
    cursor.setPosition(cursor.selectionStart())
    return editor.cursorRect(cursor).united(end)


def dispose(window):
    # Release the preview converter before Python stops its worker at exit.
    if hasattr(window, "currentTab"):
        del window.currentTab.converterProcess
    window.hide()
    window.deleteLater()
    app.sendPostedEvents(None, Core.QEvent.Type.DeferredDelete)


def editor_window(folder):
    from ReText.window import ReTextWindow
    path = folder / "Checklist.md"
    path.write_text(REPORT)
    window = ReTextWindow()
    window.showNormal()
    window.move(0, 0)
    window.setFixedSize(896, 672)
    window.openFileWrapper(str(path))
    editor = window.currentTab.editBox
    font = Gui.QFont("Menlo")
    font.setPixelSize(18)
    editor.setFont(font)
    editor.setFocus()
    app.processEvents()
    assert editor.toPlainText() == REPORT
    return window, editor, path


def edit(folder, item):
    window, editor, path = editor_window(folder)
    area = editor.viewport()
    save = window.toolBar.widgetForAction(window.actionSave)
    box = window.formattingBox
    trial = Trial(item.name, item.request + " Save the checklist.")
    try:
        if planned:
            reference, style, replacement = native.edit(trial, emit, editor)
            target = "Select the requested word"
        else:
            reference = word_rect(editor, item.word).center()
            style, replacement = item.style, item.replacement
            target = f'The word "{item.word}" in the document text'
        trial.click(window, target, area, reference, double=True)
        if not editor.textCursor().hasSelection():
            trial.block("no selection")
        if style:
            trial.click(window, "The Formatting drop-down in the toolbar", box,
                        box.rect().center())
            QTest.qWait(50)
            view = box.view()
            if not view.isVisible():
                trial.block("menu closed")
            ref = view.visualRect(box.model().index(box.findText(style), 0)).center()
            trial.click(window, f'The "{style}" item in the open Formatting menu',
                        view.viewport(), ref)
            if app.activePopupWidget():
                trial.block("menu still open")
        else:
            QTest.keyClicks(editor, replacement)
        trial.click(window, "The Save file icon in the toolbar", save, save.rect().center())
    except Refusal:
        pass
    saved = path.read_bytes()
    valid = saved == item.expected and editor.toPlainText().encode() == saved
    trial.finish(window, valid, selected=editor.textCursor().selectedText())
    (trial.path / path.name).write_bytes(saved)
    box.hidePopup()
    dispose(window)


def inputs(folder):
    window, editor, _ = editor_window(folder)
    viewport = editor.viewport()
    assert viewport.height() >= word_rect(editor, "Friday").bottom()
    viewport.grab().save(str(output / "Checklist.png"))
    boxes = {word: list(word_rect(editor, word).getRect()) for _, _, _, word in MARKS}
    (output / "boxes.json").write_text(json.dumps(boxes))
    dispose(window)


def annotate(folder, item):
    from labelme._app import MainWindow
    name, label, description, word = item
    source = (output / "Checklist.png").read_bytes()
    image = folder / "Checklist.png"
    image.write_bytes(source)
    path = image.with_suffix(".json")
    x, y, width, height = json.loads((output / "boxes.json").read_text())[word]
    labels = [mark[1] for mark in MARKS]
    window = MainWindow(config_overrides={"labels": labels, "display_label_popup": False},
                        file_or_dir=str(image), output_dir=str(folder))
    window.showNormal()
    window.setFixedSize(1120, 896)
    QTest.qWait(120)
    canvas = window._canvas_widgets.canvas
    listing = window._docks.unique_label_list
    button = next(b for b in window.findChildren(Widgets.QToolButton)
                  if b.defaultAction() == window._actions.create_point_mode and b.isVisible())
    role = Core.Qt.ItemDataRole.UserRole
    trial = Trial(name, f"Mark {description} in the checklist with the label {label}.")
    try:
        if planned:
            size = Gui.QImage.fromData(source).size()
            requested, ref = native.mark(trial, emit, source, os.environ["REACH_WORDS"], canvas,
                                         Core, size.width(), size.height())
        else:
            requested = label
            ref = canvas.transform_image_point_to_widget(point=Core.QPointF(x + width/2, y + height/2)).toPoint()
        row = next((listing.item(i) for i in range(listing.count()) if listing.item(i).data(role) == requested), None)
        if row is None:
            trial.block("unknown label")
        trial.click(window, "The Point annotation tool on the left toolbar", button, button.rect().center())
        trial.click(window, f'The "{requested}" label in the Label List on the right',
                    listing.viewport(), listing.visualItemRect(row).center())
        if not listing.selectedItems() or not listing.selectedItems()[0].data(role):
            trial.block("no label selected")
        trial.click(window, f"In the checklist image, {description}. Point at the center of the word.",
                    canvas, ref)
        window._wait_for_save()
    except Refusal:
        pass
    saved = json.loads(path.read_bytes()) if path.exists() else {}
    shapes = saved.get("shapes", [])
    valid = False
    if len(shapes) == 1 and len(shapes[0]["points"]) == 1:
        shape = shapes[0]
        px, py = shape["points"][0]
        valid = (image.read_bytes() == source and saved["imagePath"] == image.name
                 and shape["label"] == label and shape["shape_type"] == "point"
                 and x <= px < x + width and y <= py < y + height)
    trial.finish(window, valid, shapes=shapes)
    if path.exists():
        (trial.path / path.name).write_bytes(path.read_bytes())
    dispose(window)


if __name__ == "__main__":
    import tempfile
    mode, directory, test_type = sys.argv[1:]
    output = Path(directory).resolve()
    reference_only = test_type == "reference"
    planned = test_type in ("native", "adapted")
    if planned:
        import native
    assert os.environ["QT_QPA_PLATFORM"] == "offscreen"
    with tempfile.TemporaryDirectory() as private:
        home = Path(private)
        os.environ.update(HOME=private, XDG_CONFIG_HOME=private, MPLCONFIGDIR=private)
        os.chdir(home)
        if mode == "apps":
            from PyQt6 import QtCore as Core, QtGui as Gui, QtWidgets as Widgets
            from PyQt6.QtTest import QTest
        else:
            from PySide6 import QtCore as Core, QtGui as Gui, QtWidgets as Widgets
            from PySide6.QtTest import QTest
        Core.QSettings.setPath(Core.QSettings.Format.IniFormat, Core.QSettings.Scope.UserScope, private)
        app = Widgets.QApplication(["Desktop"])
        app.setStyle("Fusion")
        app.setCursorFlashTime(0)
        app.setDoubleClickInterval(1)
        if mode == "apps":
            inputs(home)
        for item in (EDITS if mode == "apps" else MARKS):
            folder = home / (item.name if mode == "apps" else item[0])
            folder.mkdir()
            os.chdir(folder)
            (edit if mode == "apps" else annotate)(folder, item)
            os.chdir(home)
        os.chdir(output)
        import gc
        gc.collect()
