import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Translate the current selection from the bar.
//
// Left click reads the primary selection (falling back to the clipboard),
// translates it, and shows the result in a popup. Right click does the same
// and puts the translation on the clipboard without opening the panel, for
// the "I just selected something and want it in Spanish" case.
Panel {
  id: root
  moduleName: "dronix.translator"
  ipcTarget: "dronix.translator"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // Text beyond this is cut before it leaves the machine; the panel says so.
  readonly property int maxChars: 5000
  readonly property string scriptPath: String(Qt.resolvedUrl("translate.sh")).replace(/^file:\/\//, "")

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property int blockPadding: Style.space(10)

  // Labels are rebuilt from the catalog, so a language switch re-renders the
  // dropdown without reopening the panel.
  readonly property var targetOptions: [
    { value: "es", label: strings.t("lang.es") },
    { value: "en", label: strings.t("lang.en") },
    { value: "pt", label: strings.t("lang.pt") },
    { value: "fr", label: strings.t("lang.fr") },
    { value: "de", label: strings.t("lang.de") },
    { value: "it", label: strings.t("lang.it") },
    { value: "ja", label: strings.t("lang.ja") },
    { value: "zh-CN", label: strings.t("lang.zh") },
    { value: "ru", label: strings.t("lang.ru") }
  ]

  // An unrecognized code in shell.json falls back to Spanish rather than
  // leaving the dropdown with a value none of its rows carry.
  property string targetLanguage: {
    var configured = String(setting("targetLanguage", "es"))
    for (var i = 0; i < targetOptions.length; i++)
      if (targetOptions[i].value === configured) return configured
    return "es"
  }

  property string sourceText: ""
  property string translatedText: ""
  property string detectedSource: ""
  property string backend: ""
  property string errorKey: ""
  property bool busy: false
  property bool fromClipboard: false
  property bool truncated: false
  property bool copied: false
  // "panel" shows the result; "copy" is the right-click path, which copies
  // and notifies instead of opening the popup.
  property string intent: "panel"

  readonly property string metaText: {
    if (busy) return strings.t("status.translating")
    if (errorKey !== "") return strings.t(errorKey)
    if (translatedText !== "") {
      var pair = languageName(detectedSource) + " → " + languageName(targetLanguage)
      if (fromClipboard) pair = strings.t("status.fromClipboard") + " · " + pair
      if (backend !== "") pair += " · " + backend
      return pair
    }
    return strings.t("status.idle")
  }

  readonly property string truncatedNote: truncated
    ? strings.t("status.truncated").arg(Commons.I18n.formatNumber(maxChars))
    : ""

  // A language code as the name the current catalog gives it; an unknown code
  // is shown as itself rather than hidden.
  function languageName(code) {
    var base = String(code || "").toLowerCase().split("-")[0]
    if (base === "" || base === "auto") return strings.t("lang.auto")
    var key = "lang." + base
    var name = strings.t(key)
    return name === key ? String(code).toUpperCase() : name
  }

  function notify(headline, body) {
    var text = String(body || "").substring(0, 400)
    Quickshell.execDetached(["omarchy-notification-send", "-g", "󰗊", String(headline), text])
  }

  function copyTranslation() {
    if (translatedText === "" || copyProc.running) return
    copyProc.payload = translatedText
    copyProc.stdinEnabled = true
    copyProc.running = true
    copied = true
    copyReset.restart()
  }

  function translate(text) {
    var value = String(text || "").trim()
    if (value === "") {
      errorKey = "error.empty"
      translatedText = ""
      busy = false
      return
    }
    if (translateProc.running) return

    truncated = value.length > maxChars
    if (truncated) value = value.substring(0, maxChars)

    sourceText = value
    translatedText = ""
    detectedSource = ""
    backend = ""
    errorKey = ""
    busy = true

    translateProc.payload = value
    translateProc.stdinEnabled = true
    translateProc.running = true
  }

  function retranslate() {
    if (sourceText !== "") translate(sourceText)
  }

  function finishTranslation(raw) {
    busy = false
    var data = null
    try { data = JSON.parse(String(raw || "").trim()) } catch (e) { data = null }

    if (!data || data.ok !== true || typeof data.translation !== "string" || data.translation.length === 0) {
      translatedText = ""
      errorKey = (data && data.error === "empty") ? "error.empty" : "error.network"
      if (intent === "copy") {
        notify(strings.t("notify.title"), strings.t(errorKey))
        intent = "panel"
      }
      return
    }

    translatedText = String(data.translation).substring(0, 8000)
    detectedSource = String(data.source || "").substring(0, 16)
    backend = String(data.backend || "").substring(0, 16)

    if (intent === "copy") {
      copyTranslation()
      notify(strings.t("notify.title"), strings.t("notify.copied"))
      intent = "panel"
    }
  }

  // The panel was just opened: read the selection, then translate it.
  function beginPanel() {
    intent = "panel"
    sourceText = ""
    inputField.text = ""
    errorKey = ""
    translatedText = ""
    detectedSource = ""
    backend = ""
    fromClipboard = false
    truncated = false
    startFromSelection()
  }

  function startFromSelection() {
    if (primaryProc.running || clipboardProc.running) return
    primaryProc.running = true
  }

  // Right click: same read, no panel, copy the result instead.
  function quickTranslate() {
    intent = "copy"
    startFromSelection()
  }

  function acceptSelection(text, isClipboard) {
    var value = String(text || "").trim()
    if (value === "") {
      noSelection()
      return
    }
    fromClipboard = isClipboard
    inputField.text = value
    translate(value)
  }

  function noSelection() {
    if (intent === "copy") {
      notify(strings.t("notify.title"), strings.t("error.noSelection"))
      intent = "panel"
      return
    }
    inputField.text = ""
    inputField.forceActiveFocus()
  }

  Timer {
    id: copyReset
    interval: 1600
    onTriggered: root.copied = false
  }

  // The translation travels over stdin: wl-copy would otherwise take it as a
  // command-line argument, readable from ps and /proc while it runs.
  Process {
    id: copyProc
    command: ["wl-copy", "--"]
    stdinEnabled: true
    property string payload: ""
    onStarted: {
      write(payload)
      payload = ""
      stdinEnabled = false
    }
  }

  // The primary selection is what a text selection puts on Wayland, so it
  // needs no keystroke and does not disturb the clipboard. wl-paste blocks
  // until a selection exists, hence the bound.
  Process {
    id: primaryProc
    command: ["timeout", "1.5", "wl-paste", "--primary", "--no-newline"]
    stdout: StdioCollector {
      id: primaryOut
      waitForEnd: true
    }
    onExited: function(exitCode) {
      var text = String(primaryOut.text || "").trim()
      if (text !== "") {
        root.acceptSelection(text, false)
        return
      }
      // Apps that do not publish a primary selection (and stale ones that
      // only kept the last copy) fall through to the clipboard.
      clipboardProc.running = true
    }
  }

  Process {
    id: clipboardProc
    command: ["timeout", "1.5", "wl-paste", "--no-newline"]
    stdout: StdioCollector {
      id: clipboardOut
      waitForEnd: true
    }
    onExited: function(exitCode) {
      var text = String(clipboardOut.text || "").trim()
      if (text !== "") root.acceptSelection(text, true)
      else root.noSelection()
    }
  }

  // The text travels over stdin, never argv, and the script has its own
  // request timeouts; this bound only stops a wedged script from holding the
  // panel in "translating" forever.
  Process {
    id: translateProc
    command: ["timeout", "25", "bash", root.scriptPath, root.targetLanguage]
    stdinEnabled: true
    property string payload: ""
    stdout: StdioCollector {
      id: translateOut
      waitForEnd: true
    }
    onStarted: {
      write(payload + "\n")
      payload = ""
      stdinEnabled = false
    }
    onExited: function(exitCode) {
      root.finishTranslation(translateOut.text)
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰗊"
    active: root.busy
    tooltipText: strings.t("plugin.tooltip").arg(root.languageName(root.targetLanguage))

    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) root.quickTranslate()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    // Without this the layer surface takes focus but Qt has no item inside it
    // focused, so Esc and the other panel keys never fire.
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(460))
    contentHeight: panel.fittedContentHeight(keyCatcher.implicitHeight, Style.space(720))

    onOpenChanged: if (open) root.beginPanel()

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      blocked: inputField.activeFocus || languageDropdown.popupOpen
      onCloseRequested: root.close()

      ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Style.space(10)

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(10)

          Text {
            textFormat: Text.PlainText
            text: strings.t("plugin.name")
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
            elide: Text.ElideRight
            Layout.fillWidth: true
          }

          Dropdown {
            id: languageDropdown
            Layout.preferredWidth: Style.space(148)
            showLabel: false
            value: root.targetLanguage
            options: root.targetOptions
            foreground: root.foreground
            accent: Commons.Color.accent
            fontFamily: root.fontFamily
            rowHeight: Style.space(30)
            popupRowHeight: Style.space(30)
            onChanged: function(value) {
              root.targetLanguage = value
              Quickshell.execDetached(["omarchy", "bar", "set", root.moduleName, "targetLanguage", value])
              if (root.sourceText !== "") root.retranslate()
            }
          }
        }

        // What was selected, kept dim and short: it is context for the
        // translation, not the thing being read.
        Text {
          Layout.fillWidth: true
          visible: root.sourceText !== ""
          text: root.sourceText
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          maximumLineCount: 3
          elide: Text.ElideRight
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          lineHeight: 1.3
        }

        // Selectable so a phrase inside the translation can be copied on its
        // own; the whole thing still has its button.
        Rectangle {
          Layout.fillWidth: true
          visible: root.translatedText !== "" || root.busy || root.errorKey !== ""
          Layout.preferredHeight: Math.max(
            Style.space(52),
            Math.min(resultEdit.implicitHeight + root.blockPadding * 2, Style.space(230))
          )
          radius: Style.cornerRadius
          color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.05)
          border.width: 1
          border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.12)

          Flickable {
            id: resultFlick
            anchors.fill: parent
            anchors.margins: root.blockPadding
            clip: true
            contentWidth: width
            contentHeight: resultEdit.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            TextEdit {
              id: resultEdit
              width: resultFlick.width
              readOnly: true
              selectByMouse: true
              textFormat: TextEdit.PlainText
              wrapMode: TextEdit.Wrap
              text: root.translatedText
              color: root.foreground
              selectionColor: Style.selectionFillFor(root.foreground, Commons.Color.accent)
              selectedTextColor: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
            }

            ScrollBar.vertical: ScrollBar { }
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(8)

          ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.space(2)

            Text {
              Layout.fillWidth: true
              textFormat: Text.PlainText
              text: root.metaText
              color: root.errorKey !== "" ? Commons.Color.urgent : root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }

            Text {
              Layout.fillWidth: true
              visible: root.truncatedNote !== ""
              textFormat: Text.PlainText
              text: root.truncatedNote
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }
          }

          Button {
            text: root.copied ? strings.t("button.copied") : strings.t("button.copy")
            iconText: "󰆏"
            bordered: true
            fontSize: Style.font.bodySmall
            foreground: root.foreground
            accent: Commons.Color.accent
            enabled: root.translatedText !== ""
            onClicked: root.copyTranslation()
          }

          Button {
            text: strings.t("button.retry")
            iconText: "󰑐"
            bordered: true
            fontSize: Style.font.bodySmall
            foreground: root.foreground
            accent: Commons.Color.accent
            enabled: root.sourceText !== "" && !root.busy
            onClicked: root.retranslate()
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(8)
          // The manual line is the fallback, not part of the normal flow: it
          // is there only when there was nothing to translate, so a selection
          // that already arrived keeps the panel to the text and its actions.
          visible: root.sourceText === ""

          TextField {
            id: inputField
            Layout.fillWidth: true
            placeholderText: strings.t("label.input")
            foreground: root.foreground
            accent: Commons.Color.accent
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Escape) {
                root.close()
                event.accepted = true
              }
            }
            onAccepted: root.translate(text)
          }

          Button {
            text: strings.t("button.translate")
            bordered: true
            fontSize: Style.font.bodySmall
            foreground: root.foreground
            accent: Commons.Color.accent
            enabled: !root.busy
            onClicked: root.translate(inputField.text)
          }
        }
      }
    }
  }
}
