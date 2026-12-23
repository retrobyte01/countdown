import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

BarWidget {
  id: root
  moduleName: "dih.countdown"

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // ---- Theme & locale ----
  readonly property color popupText: Commons.Color.popups.text
  readonly property color dimText: Util.alpha(popupText, 0.68)
  readonly property color mutedText: Util.alpha(popupText, 0.48)
  readonly property color accentColor: Commons.Color.accent
  readonly property color urgentColor: bar ? bar.urgent : Commons.Color.urgent
  readonly property color toneColor: isUrgent ? urgentColor : accentColor
  readonly property color cardFill: Util.alpha(popupText, 0.06)
  readonly property color cardBorder: Util.alpha(popupText, 0.14)
  readonly property color rowHoverFill: Util.alpha(popupText, 0.09)
  readonly property color badgeFill: Util.alpha(toneColor, 0.14)
  readonly property color badgeBorder: Util.alpha(toneColor, 0.30)
  readonly property color urgentBannerFill: Util.alpha(urgentColor, 0.12)
  readonly property color urgentBannerBorder: Util.alpha(urgentColor, 0.30)
  readonly property color trackFill: Util.alpha(popupText, 0.12)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property var formatLocale: Qt.locale(Commons.I18n.formatLocale)

  // ---- Storage ----
  readonly property string homeDir: Quickshell.env("HOME") || ""
  readonly property string stateBase: Quickshell.env("XDG_STATE_HOME") || (homeDir + "/.local/state")
  readonly property string stateDir: stateBase + "/omarchy/countdown"
  readonly property string stateFilePath: stateDir + "/state.json"

  property bool storageReady: false
  property bool storageLoaded: false
  property bool storageWriteBlocked: true
  property string lastSerializedText: ""

  // ---- Persisted multi-countdown state ----
  property var items: []
  property string pinnedId: ""

  // Optional single-item override properties for `omarchy agent look plugin --set`
  property string eventTitle: ""
  property string targetIso: ""

  // ---- UI state ----
  property bool popupOpen: false
  property bool editing: false
  property bool syncingFields: false
  property string editingItemId: "" // empty = adding new countdown
  property string draftTitle: ""
  property string draftDate: ""
  property string draftTime: ""
  property string selectedPresetKey: ""
  property string formError: ""
  property real nowMs: Date.now()

  // ---- Single-pass evaluated countdowns ----
  readonly property var sourceItems: {
    if (root.items && root.items.length > 0) return root.items
    if (root.targetIso !== "") {
      return [{ id: "preview-1", title: root.eventTitle, targetIso: root.targetIso, createdMs: 0 }]
    }
    return []
  }
  readonly property var evaluatedItems: Model.evaluateItems(root.sourceItems, root.nowMs)
  readonly property var featuredItem: Model.pickFeaturedItem(root.evaluatedItems, root.pinnedId)
  readonly property bool hasTarget: featuredItem !== null
  readonly property var countdown: featuredItem ? featuredItem.countdown : Model.computeCountdown("", root.nowMs)
  readonly property bool isPast: hasTarget && countdown.isPast
  readonly property bool isNow: hasTarget && countdown.isNow
  readonly property bool isUrgent: hasTarget && (isPast || isNow)
  readonly property var progressValue: featuredItem ? featuredItem.progress : null
  readonly property bool showProgress: progressValue !== null && !isUrgent
  readonly property int progressPercent: showProgress ? Math.round(progressValue * 100) : 0
  readonly property bool canAddMore: (root.items ? root.items.length : 0) < Model.MAX_ITEMS
  readonly property int extraCount: Math.max(0, evaluatedItems.length - 1)

  readonly property var draftBuilt: Model.buildTargetIso(root.draftDate, root.draftTime)
  readonly property var draftCountdown: draftBuilt.ok ? Model.computeCountdown(draftBuilt.iso, root.nowMs) : null

  readonly property string displayTitle: {
    if (!featuredItem) return strings.t("widget.title")
    var clean = Model.sanitizeTitle(featuredItem.title)
    return clean !== "" ? clean : strings.t("widget.title")
  }
  readonly property string barIcon: {
    if (!hasTarget) return "󰧓"
    if (isNow) return "󰃯"
    if (isPast) return "󰀠"
    return "󰧓"
  }
  readonly property string compactLabel: featuredItem ? featuredItem.compactLabel : ""
  readonly property string barText: {
    if (!hasTarget) return barIcon
    if (root.vertical) return compactLabel
    return barIcon + " " + compactLabel
  }

  function itemDisplayTitle(item) {
    var clean = item ? Model.sanitizeTitle(item.title) : ""
    return clean !== "" ? clean : strings.t("widget.title")
  }

  function itemIcon(c) {
    if (!c || !c.hasTarget) return "󰧓"
    if (c.isNow) return "󰃯"
    if (c.isPast) return "󰀠"
    return "󰧓"
  }

  function formatNightsLabel(c) {
    if (!c || !c.hasTarget) return ""
    var n = c.nightsRemaining
    if (n > 0) return strings.tn("status.nightsRemaining", n).arg(Commons.I18n.formatNumber(n))
    if (n === 0) return strings.t("status.nightsToday")
    var ago = Math.abs(n)
    return strings.tn("status.nightsAgo", ago).arg(Commons.I18n.formatNumber(ago))
  }

  function formatUnit(value, padded) {
    var num = Math.max(0, Math.floor(Number(value) || 0))
    if (padded && num < 10) {
      return Commons.I18n.formatNumber(0) + Commons.I18n.formatNumber(num)
    }
    return Commons.I18n.formatNumber(num)
  }

  function formatDurationSummary(c) {
    if (!c || !c.hasTarget) return ""
    var parts = []
    if (c.days > 0) {
      parts.push(strings.tn("duration.days", c.days).arg(Commons.I18n.formatNumber(c.days)))
    }
    if (c.hours > 0) {
      parts.push(strings.tn("duration.hours", c.hours).arg(Commons.I18n.formatNumber(c.hours)))
    }
    if (c.days === 0 && c.minutes > 0) {
      parts.push(strings.tn("duration.minutes", c.minutes).arg(Commons.I18n.formatNumber(c.minutes)))
    }
    if (parts.length === 0) return strings.t("duration.lessThanMinute")
    return parts.join(" ")
  }

  function formatTargetDateTime(c) {
    if (!c || !c.hasTarget || !c.targetDate) return ""
    return c.targetDate.toLocaleString(root.formatLocale, "ddd, d MMM yyyy · HH:mm")
  }

  // Sanitize dynamic title before passing to Omarchy-owned bar tooltip.
  readonly property string safeTooltipTitle: Model.sanitizeForSharedText(root.displayTitle)
  readonly property string barTooltipText: {
    if (!hasTarget) return strings.t("widget.emptyTooltip")
    var base
    if (isNow) {
      base = strings.t("widget.tooltipDueNow").arg(safeTooltipTitle)
    } else {
      var summary = formatDurationSummary(countdown)
      if (isPast) {
        base = strings.t("widget.tooltipPast").arg(safeTooltipTitle).arg(summary)
      } else {
        base = strings.t("widget.tooltipUpcoming")
          .arg(safeTooltipTitle)
          .arg(summary)
          .arg(formatTargetDateTime(countdown))
      }
    }
    if (extraCount > 0) {
      base += strings.tn("widget.tooltipMore", extraCount).arg(Commons.I18n.formatNumber(extraCount))
    }
    return base
  }

  readonly property string headerSubtitleText: {
    if (root.editing || !hasTarget) return ""
    return formatTargetDateTime(countdown)
  }

  readonly property string draftPreviewText: {
    if (!draftCountdown || !draftCountdown.hasTarget) return ""
    var targetLabel = formatTargetDateTime(draftCountdown)
    if (draftCountdown.isNow) return strings.t("form.previewNow").arg(targetLabel)
    var summary = formatDurationSummary(draftCountdown)
    if (draftCountdown.isPast) return strings.t("form.previewPast").arg(summary).arg(targetLabel)
    return strings.t("form.previewUpcoming").arg(summary).arg(targetLabel)
  }

  // ---- Draft field sync (avoids broken declarative TextInput.text bindings) ----
  function syncDraftFields() {
    root.syncingFields = true
    titleField.text = root.draftTitle
    dateField.text = root.draftDate
    timeField.text = root.draftTime
    root.syncingFields = false
  }

  function scheduleMinuteTick() {
    minuteTimer.stop()
    if (!root.hasTarget || root.popupOpen) return
    minuteTimer.interval = Model.msUntilNextMinute(Date.now())
    minuteTimer.start()
  }

  // ---- Actions ----
  function close() {
    popupOpen = false
    editing = false
    editingItemId = ""
    formError = ""
    selectedPresetKey = ""
  }

  function openAdd() {
    if (!canAddMore) {
      root.formError = strings.t("form.errorLimitReached").arg(Commons.I18n.formatNumber(Model.MAX_ITEMS))
      return
    }
    root.nowMs = Date.now()
    var preset = Model.addDaysPreset(root.nowMs, 7)
    root.editingItemId = ""
    root.draftTitle = ""
    root.draftDate = preset.dateText
    root.draftTime = preset.timeText
    root.selectedPresetKey = preset.key
    root.formError = ""
    root.editing = true
    root.popupOpen = true
    syncDraftFields()
    Qt.callLater(function() {
      if (root.editing) {
        syncDraftFields()
        titleField.forceActiveFocus()
      }
    })
  }

  function openEditFeatured() {
    if (!featuredItem) {
      openAdd()
      return
    }
    root.nowMs = Date.now()
    root.editingItemId = featuredItem.id
    root.draftTitle = Model.sanitizeTitle(featuredItem.title)
    root.draftDate = featuredItem.countdown.dateText
    root.draftTime = featuredItem.countdown.timeText
    root.selectedPresetKey = ""
    root.formError = ""
    root.editing = true
    root.popupOpen = true
    syncDraftFields()
    Qt.callLater(function() {
      if (root.editing) {
        syncDraftFields()
        titleField.forceActiveFocus()
      }
    })
  }

  function cancelEdit() {
    root.editing = false
    root.editingItemId = ""
    root.formError = ""
    root.selectedPresetKey = ""
  }

  function selectItem(id) {
    if (!Model.isSafeId(id) || id === root.pinnedId) return
    root.pinnedId = id
    root.nowMs = Date.now()
    persistState()
  }

  function applyPreset(preset) {
    if (!preset) return
    root.nowMs = Date.now()
    root.draftDate = preset.dateText
    root.draftTime = preset.timeText
    root.selectedPresetKey = preset.key || ""
    root.formError = ""
    syncDraftFields()
  }

  function saveDraft() {
    var titleText = titleField.text
    var dateText = dateField.text
    var timeText = timeField.text
    var built = Model.buildTargetIso(dateText, timeText)
    if (!built.ok) {
      root.formError = built.error === "invalidTime"
        ? strings.t("form.errorInvalidTime")
        : strings.t("form.errorInvalidDate")
      if (built.error === "invalidTime") timeField.forceActiveFocus()
      else dateField.forceActiveFocus()
      return
    }

    var now = Date.now()
    var result = Model.upsertItem(root.items, {
      id: root.editingItemId,
      title: titleText,
      targetIso: built.iso
    }, now)
    if (!result.ok) {
      root.formError = strings.t("form.errorLimitReached").arg(Commons.I18n.formatNumber(Model.MAX_ITEMS))
      return
    }

    root.nowMs = now
    root.items = result.items
    root.pinnedId = result.id
    root.editingItemId = ""
    root.formError = ""
    root.selectedPresetKey = ""
    root.editing = false
    persistState()
    scheduleMinuteTick()
  }

  function deleteFeatured() {
    if (!featuredItem) return
    var nextItems = Model.removeItem(root.items, featuredItem.id)
    root.items = nextItems
    root.nowMs = Date.now()
    var evaluated = Model.evaluateItems(nextItems, root.nowMs)
    root.pinnedId = evaluated.length > 0 ? evaluated[0].id : ""
    root.formError = ""
    root.selectedPresetKey = ""
    root.editing = false
    persistState()
    scheduleMinuteTick()
  }

  function loadStateFromText(rawText) {
    var result = Model.parseStateJson(rawText)
    if (!result.ok) {
      root.storageLoaded = false
      root.storageWriteBlocked = true
      console.warn("dih.countdown: refusing to overwrite invalid state file (" + result.error + "):", root.stateFilePath)
      return
    }
    root.items = result.items
    root.pinnedId = result.pinnedId
    // Preserve exact text if loaded from v1 so we don't rewrite until user edits.
    root.lastSerializedText = rawText.trim() !== "" && result.items.length > 0 && rawText.indexOf("\"version\": 2") === -1
      ? rawText
      : Model.serializeState(result.items, result.pinnedId)
    root.storageLoaded = true
    root.storageWriteBlocked = false
    root.nowMs = Date.now()
    scheduleMinuteTick()
  }

  function persistState() {
    if (!root.storageReady || !root.storageLoaded || root.storageWriteBlocked) return
    var serialized = Model.serializeState(root.items, root.pinnedId)
    if (serialized === root.lastSerializedText) return
    root.lastSerializedText = serialized
    stateFile.setText(serialized)
  }

  onPopupOpenChanged: {
    if (popupOpen) {
      minuteTimer.stop()
      root.nowMs = Date.now()
    } else {
      scheduleMinuteTick()
    }
  }

  // ---- Storage init & file watcher ----
  Process {
    id: initDirProc
    command: ["mkdir", "-p", root.stateDir]
    onExited: function(exitCode) {
      if (exitCode === 0) {
        root.storageLoaded = false
        root.storageWriteBlocked = true
        root.storageReady = true
      } else {
        root.storageLoaded = false
        root.storageWriteBlocked = true
        console.warn("dih.countdown: failed to prepare state directory (exit " + exitCode + "):", root.stateDir)
      }
    }
  }

  Component.onCompleted: {
    if (root.stateDir !== "") initDirProc.running = true
  }

  FileView {
    id: stateFile
    path: root.storageReady ? root.stateFilePath : ""
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: {
      if (!root.storageReady) return
      root.loadStateFromText(text())
    }
    onFileChanged: {
      if (!root.storageReady) return
      root.storageLoaded = false
      stateFile.reload()
    }
    onLoadFailed: function(error) {
      if (!root.storageReady) return
      if (error === FileViewError.FileNotFound) {
        root.storageLoaded = true
        root.storageWriteBlocked = false
        return
      }
      root.storageLoaded = false
      root.storageWriteBlocked = true
      console.warn("dih.countdown: refusing to overwrite unreadable state file (" + FileViewError.toString(error) + "):", root.stateFilePath)
    }
  }

  // Minute-boundary aligned single-shot timer: zero drift, zero idle CPU when empty.
  Timer {
    id: minuteTimer
    repeat: false
    onTriggered: {
      root.nowMs = Date.now()
      root.scheduleMinuteTick()
    }
  }

  // Live 1-second timer runs only while the popup card is open.
  Timer {
    interval: 1000
    running: root.popupOpen && (root.hasTarget || root.editing)
    repeat: true
    onTriggered: root.nowMs = Date.now()
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.barText
    active: root.isUrgent
    tooltipText: root.barTooltipText
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        if (root.hasTarget) root.openEditFeatured()
        else root.openAdd()
      } else {
        if (!root.popupOpen) root.nowMs = Date.now()
        if (root.popupOpen) root.close()
        else root.popupOpen = true
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(360))
    contentHeight: popup.fittedContentHeight(contentColumn.implicitHeight)

    Column {
      id: contentColumn
      width: parent.width
      spacing: Style.space(12)

      Keys.onEscapePressed: {
        if (root.editing) root.cancelEdit()
        else root.close()
      }

      // ---- Header (single + button to add, or × to cancel editing) ----
      Item {
        width: parent.width
        implicitHeight: Math.max(headerBadge.height, headerTextCol.implicitHeight, headerActionBtn.implicitHeight)

        BorderSurface {
          id: headerBadge
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(32)
          height: Style.space(32)
          radius: Style.cornerRadius
          color: root.badgeFill
          borderSpec: Border.flat(root.badgeBorder, Math.max(1, Style.normalBorderWidth))

          PlainText {
            anchors.centerIn: parent
            text: root.editing ? (root.editingItemId !== "" ? "󰏫" : "󰐕") : root.barIcon
            color: root.toneColor
            font.family: root.fontFamily
            font.pixelSize: Style.font.subtitle
          }
        }

        Column {
          id: headerTextCol
          anchors.left: headerBadge.right
          anchors.leftMargin: Style.space(10)
          anchors.right: headerActionBtn.visible ? headerActionBtn.left : parent.right
          anchors.rightMargin: headerActionBtn.visible ? Style.space(8) : 0
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(1)

          PlainText {
            width: parent.width
            text: root.editing
              ? (root.editingItemId !== "" ? strings.t("form.headingEdit") : strings.t("form.headingAdd"))
              : root.displayTitle
            color: root.popupText
            font.family: root.fontFamily
            font.pixelSize: Style.font.subtitle
            font.bold: true
            elide: Text.ElideRight
          }

          PlainText {
            visible: root.headerSubtitleText !== ""
            width: parent.width
            text: root.headerSubtitleText
            color: root.dimText
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }
        }

        Button {
          id: headerActionBtn
          visible: root.editing || root.canAddMore
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          iconText: root.editing ? "󰅖" : "󰐕"
          tooltipText: root.editing ? strings.t("action.cancel") : strings.t("action.add")
          horizontalPadding: Style.space(7)
          verticalPadding: Style.space(5)
          bordered: !root.editing && root.hasTarget
          foreground: root.editing ? root.dimText : root.popupText
          onClicked: {
            if (root.editing) root.cancelEdit()
            else root.openAdd()
          }
        }
      }

      // Subtle divider
      Rectangle {
        width: parent.width
        height: 1
        color: root.cardBorder
      }

      // ---- Display view ----
      Column {
        visible: !root.editing && root.hasTarget
        width: parent.width
        spacing: Style.space(12)

        // Hero stat tiles
        Row {
          id: tileRow
          width: parent.width
          spacing: Style.space(6)
          readonly property real gap: Style.space(6)
          readonly property real baseTileWidth: Math.floor((width - gap * 3) / 4)

          Repeater {
            model: [
              { value: root.formatUnit(root.countdown.days, false), unit: strings.t("unit.days"), emphasize: true, soften: false },
              { value: root.formatUnit(root.countdown.hours, true), unit: strings.t("unit.hours"), emphasize: false, soften: false },
              { value: root.formatUnit(root.countdown.minutes, true), unit: strings.t("unit.minutes"), emphasize: false, soften: false },
              { value: root.formatUnit(root.countdown.seconds, true), unit: strings.t("unit.seconds"), emphasize: false, soften: true }
            ]

            BorderSurface {
              required property var modelData
              required property int index
              width: index === 3 ? (tileRow.width - (tileRow.baseTileWidth + tileRow.gap) * 3) : tileRow.baseTileWidth
              height: Style.space(68)
              radius: Style.cornerRadius
              color: modelData.emphasize ? root.badgeFill : root.cardFill
              borderSpec: Border.flat(
                modelData.emphasize ? root.badgeBorder : root.cardBorder,
                Math.max(1, Style.normalBorderWidth)
              )

              // Accent top hairline on the primary DAYS tile
              Rectangle {
                visible: modelData.emphasize
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Style.space(2)
                color: root.toneColor
              }

              Column {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: modelData.emphasize ? 1 : 0
                spacing: Style.space(3)

                PlainText {
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: modelData.value
                  color: modelData.soften ? root.dimText : root.popupText
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.title + Style.space(2)
                  font.bold: true
                }

                PlainText {
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: modelData.unit
                  color: modelData.emphasize ? root.toneColor : root.mutedText
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: modelData.emphasize
                }
              }
            }
          }
        }

        // Nights remaining row (+ progress bar when createdMs exists and target is upcoming)
        Column {
          visible: root.hasTarget && !root.isUrgent
          width: parent.width
          spacing: Style.space(6)

          Item {
            width: parent.width
            implicitHeight: Math.max(nightsRow.implicitHeight, progressPercentText.implicitHeight)

            Row {
              id: nightsRow
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(6)

              PlainText {
                text: "󰖔"
                color: root.accentColor
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                anchors.verticalCenter: parent.verticalCenter
              }

              PlainText {
                text: root.formatNightsLabel(root.countdown)
                color: root.dimText
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                anchors.verticalCenter: parent.verticalCenter
              }
            }

            PlainText {
              id: progressPercentText
              visible: root.showProgress
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              text: strings.t("status.progress").arg(Commons.I18n.formatNumber(root.progressPercent))
              color: root.mutedText
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }

          Rectangle {
            visible: root.showProgress
            width: parent.width
            height: Style.space(5)
            radius: Style.cornerRadius > 0 ? height / 2 : 0
            color: root.trackFill
            clip: true

            Rectangle {
              anchors.left: parent.left
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              width: Math.max(root.progressPercent > 0 ? parent.height : 0, parent.width * (root.progressValue || 0))
              radius: parent.radius
              color: root.toneColor

              Behavior on width {
                NumberAnimation {
                  duration: Style.duration(180)
                  easing.type: Easing.Bezier
                  easing.bezierCurve: Style.easeOut
                }
              }
            }
          }
        }

        // Status banner when overdue or due now
        BorderSurface {
          visible: root.isUrgent
          width: parent.width
          height: bannerRow.implicitHeight + Style.space(12)
          radius: Style.cornerRadius
          color: root.urgentBannerFill
          borderSpec: Border.flat(root.urgentBannerBorder, Math.max(1, Style.normalBorderWidth))

          Row {
            id: bannerRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(7)

            PlainText {
              id: bannerIcon
              text: root.isNow ? "󰃯" : "󰀠"
              color: root.urgentColor
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              anchors.verticalCenter: parent.verticalCenter
            }

            PlainText {
              width: Math.max(0, parent.width - bannerIcon.implicitWidth - parent.spacing)
              wrapMode: Text.WordWrap
              text: root.isNow
                ? strings.t("status.now")
                : strings.t("status.past").arg(root.formatDurationSummary(root.countdown))
              color: root.urgentColor
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.bold: true
              anchors.verticalCenter: parent.verticalCenter
            }
          }
        }

        // Single hero footer: Edit (no duplicate!) and Delete/Clear
        Item {
          width: parent.width
          implicitHeight: Math.max(editBtn.implicitHeight, deleteBtn.implicitHeight)

          Button {
            id: editBtn
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: strings.t("action.edit")
            iconText: "󰏫"
            bordered: true
            foreground: root.popupText
            onClicked: root.openEditFeatured()
          }

          Button {
            id: deleteBtn
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.evaluatedItems.length > 1 ? strings.t("action.delete") : strings.t("action.clear")
            iconText: "󰩹"
            foreground: root.dimText
            onClicked: root.deleteFeatured()
          }
        }

        // ---- Multi-countdown list (shown when 2+ countdowns exist) ----
        Column {
          visible: root.evaluatedItems.length > 1
          width: parent.width
          spacing: Style.space(6)

          Rectangle {
            width: parent.width
            height: 1
            color: root.cardBorder
          }

          PlainText {
            width: parent.width
            text: strings.t("list.heading").arg(Commons.I18n.formatNumber(root.evaluatedItems.length))
            color: root.mutedText
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }

          Flickable {
            width: parent.width
            height: Math.min(listColumn.implicitHeight, Style.space(184))
            contentWidth: width
            contentHeight: listColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
              id: listColumn
              width: parent.width
              spacing: Style.space(4)

              Repeater {
                model: root.evaluatedItems

                BorderSurface {
                  required property var modelData
                  readonly property bool isSelected: root.featuredItem && modelData.id === root.featuredItem.id
                  readonly property bool itemUrgent: modelData.countdown.isPast || modelData.countdown.isNow
                  readonly property color rowTone: itemUrgent ? root.urgentColor : root.accentColor

                  width: listColumn.width
                  height: Style.space(34)
                  radius: Style.cornerRadius
                  color: rowMouse.containsMouse
                    ? root.rowHoverFill
                    : (isSelected ? Util.alpha(rowTone, 0.11) : root.cardFill)
                  borderSpec: Border.flat(
                    isSelected ? Util.alpha(rowTone, 0.34) : root.cardBorder,
                    Math.max(1, Style.normalBorderWidth)
                  )

                  Behavior on color {
                    ColorAnimation {
                      duration: Style.duration(120)
                      easing.type: Easing.OutCubic
                    }
                  }

                  Rectangle {
                    visible: isSelected
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Style.space(2)
                    color: rowTone
                  }

                  PlainText {
                    id: rowIcon
                    anchors.left: parent.left
                    anchors.leftMargin: Style.space(10)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.itemIcon(modelData.countdown)
                    color: isSelected || itemUrgent ? rowTone : root.dimText
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                  }

                  PlainText {
                    anchors.left: rowIcon.right
                    anchors.leftMargin: Style.space(8)
                    anchors.right: rowDelta.left
                    anchors.rightMargin: Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.itemDisplayTitle(modelData)
                    color: isSelected ? root.popupText : root.dimText
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.bold: isSelected
                    elide: Text.ElideRight
                  }

                  PlainText {
                    id: rowDelta
                    anchors.right: parent.right
                    anchors.rightMargin: Style.space(10)
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.countdown.isNow ? strings.t("list.now") : modelData.compactLabel
                    color: itemUrgent ? root.urgentColor : (isSelected ? root.popupText : root.dimText)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.bold: isSelected || itemUrgent
                  }

                  MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectItem(modelData.id)
                  }
                }
              }
            }
          }
        }
      }

      // ---- Empty state ----
      Column {
        visible: !root.editing && !root.hasTarget
        width: parent.width
        spacing: Style.space(10)
        topPadding: Style.space(6)
        bottomPadding: Style.space(2)

        BorderSurface {
          anchors.horizontalCenter: parent.horizontalCenter
          width: Style.space(44)
          height: Style.space(44)
          radius: Style.cornerRadius
          color: root.badgeFill
          borderSpec: Border.flat(root.badgeBorder, Math.max(1, Style.normalBorderWidth))

          PlainText {
            anchors.centerIn: parent
            text: "󰧓"
            color: root.accentColor
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
          }
        }

        Column {
          width: parent.width
          spacing: Style.space(4)

          PlainText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: strings.t("empty.heading")
            color: root.popupText
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            font.bold: true
          }

          PlainText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: strings.t("empty.body")
            color: root.dimText
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
        }

        Button {
          anchors.horizontalCenter: parent.horizontalCenter
          text: strings.t("empty.action")
          iconText: "󰐕"
          bordered: true
          selected: true
          horizontalPadding: Style.space(16)
          foreground: root.popupText
          onClicked: root.openAdd()
        }
      }

      // ---- Add / Edit form ----
      Column {
        visible: root.editing
        width: parent.width
        spacing: Style.space(10)

        // Quick preset chips
        Column {
          width: parent.width
          spacing: Style.space(4)

          PlainText {
            text: strings.t("form.presetsLabel")
            color: root.mutedText
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }

          Row {
            id: presetRow
            width: parent.width
            spacing: Style.space(6)
            readonly property real gap: Style.space(6)
            readonly property real baseChipWidth: Math.floor((width - gap * 3) / 4)

            Repeater {
              model: [
                { key: "d1", label: strings.t("form.preset1d"), kind: "days", value: 1 },
                { key: "d7", label: strings.t("form.preset7d"), kind: "days", value: 7 },
                { key: "d30", label: strings.t("form.preset30d"), kind: "days", value: 30 },
                { key: "newYear", label: strings.t("form.presetNewYear"), kind: "newYear", value: 0 }
              ]

              Button {
                required property var modelData
                required property int index
                width: index === 3 ? (presetRow.width - (presetRow.baseChipWidth + presetRow.gap) * 3) : presetRow.baseChipWidth
                text: modelData.label
                fontSize: Style.font.bodySmall
                horizontalPadding: Style.space(4)
                verticalPadding: Style.space(5)
                bordered: true
                selected: root.selectedPresetKey === modelData.key
                foreground: root.popupText
                onClicked: {
                  var preset = modelData.kind === "newYear"
                    ? Model.nextNewYearPreset(Date.now())
                    : Model.addDaysPreset(Date.now(), modelData.value)
                  root.applyPreset(preset)
                }
              }
            }
          }
        }

        // Title input
        Column {
          width: parent.width
          spacing: Style.space(3)

          PlainText {
            text: strings.t("form.titleLabel")
            color: root.dimText
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }

          TextField {
            id: titleField
            width: parent.width
            maximumLength: Model.MAX_TITLE_LENGTH
            placeholderText: strings.t("form.titlePlaceholder")
            foreground: root.popupText
            KeyNavigation.tab: dateField
            KeyNavigation.backtab: timeField
            Keys.onEscapePressed: root.cancelEdit()
            onTextChanged: {
              if (root.syncingFields) return
              root.draftTitle = text
            }
            onAccepted: dateField.forceActiveFocus()
          }
        }

        // Date + Time inputs
        Row {
          id: dateTimeRow
          width: parent.width
          spacing: Style.space(8)
          readonly property real gap: Style.space(8)
          readonly property real dateWidth: Math.floor((width - gap) * 0.62)

          Column {
            width: dateTimeRow.dateWidth
            spacing: Style.space(3)

            PlainText {
              text: strings.t("form.dateLabel")
              color: root.dimText
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            TextField {
              id: dateField
              width: parent.width
              placeholderText: strings.t("form.datePlaceholder")
              foreground: root.popupText
              KeyNavigation.tab: timeField
              KeyNavigation.backtab: titleField
              Keys.onEscapePressed: root.cancelEdit()
              onTextChanged: {
                if (root.syncingFields) return
                root.draftDate = text
                root.selectedPresetKey = ""
                root.formError = ""
              }
              onAccepted: timeField.forceActiveFocus()
            }
          }

          Column {
            width: dateTimeRow.width - dateTimeRow.dateWidth - dateTimeRow.gap
            spacing: Style.space(3)

            PlainText {
              text: strings.t("form.timeLabel")
              color: root.dimText
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            TextField {
              id: timeField
              width: parent.width
              placeholderText: strings.t("form.timePlaceholder")
              foreground: root.popupText
              KeyNavigation.tab: titleField
              KeyNavigation.backtab: dateField
              Keys.onEscapePressed: root.cancelEdit()
              onTextChanged: {
                if (root.syncingFields) return
                root.draftTime = text
                root.selectedPresetKey = ""
                root.formError = ""
              }
              onAccepted: root.saveDraft()
            }
          }
        }

        // Live preview OR validation error
        BorderSurface {
          visible: root.formError !== "" || root.draftPreviewText !== ""
          width: parent.width
          height: previewText.implicitHeight + Style.space(10)
          radius: Style.cornerRadius
          color: root.formError !== "" ? root.urgentBannerFill : root.cardFill
          borderSpec: Border.flat(
            root.formError !== "" ? root.urgentBannerBorder : root.cardBorder,
            Math.max(1, Style.normalBorderWidth)
          )

          PlainText {
            id: previewText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            wrapMode: Text.WordWrap
            text: root.formError !== "" ? root.formError : root.draftPreviewText
            color: root.formError !== ""
              ? root.urgentColor
              : (root.draftCountdown && (root.draftCountdown.isPast || root.draftCountdown.isNow) ? root.urgentColor : root.dimText)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        // Save / Cancel footer
        Item {
          width: parent.width
          implicitHeight: Math.max(saveBtn.implicitHeight, cancelBtn.implicitHeight)

          Button {
            id: saveBtn
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: strings.t("action.save")
            iconText: "󰄬"
            bordered: true
            selected: true
            horizontalPadding: Style.space(14)
            foreground: root.popupText
            onClicked: root.saveDraft()
          }

          Button {
            id: cancelBtn
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: strings.t("action.cancel")
            foreground: root.dimText
            onClicked: root.cancelEdit()
          }
        }
      }
    }
  }
}
