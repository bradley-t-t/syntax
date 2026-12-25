import AppKit

@MainActor
enum MainMenu {
    static func make() -> NSMenu {
        let main = NSMenu()
        for menu in [appMenu(), fileMenu(), editMenu(), formatMenu(), viewMenu(), windowMenu(), helpMenu()] {
            add(menu, to: main)
        }
        return main
    }

    private static func appMenu() -> NSMenu {
        let menu = NSMenu(title: "Syntax")
        add("About Syntax", #selector(AppDelegate.showAbout(_:)), to: menu)
        if UpdateService.isSupported { add("Check for Updates…", #selector(AppDelegate.checkForUpdates(_:)), to: menu) }
        menu.addItem(.separator())
        add("Settings…", #selector(AppDelegate.showSettings(_:)), ",", to: menu)
        add("Default Editor…", #selector(AppDelegate.showDefaultEditorSettings(_:)), to: menu)
        menu.addItem(.separator())
        let services = NSMenu(title: "Services")
        add(services, to: menu)
        NSApp.servicesMenu = services
        menu.addItem(.separator())
        add("Hide Syntax", #selector(NSApplication.hide(_:)), "h", to: menu)
        add("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option], to: menu)
        add("Show All", #selector(NSApplication.unhideAllApplications(_:)), to: menu)
        menu.addItem(.separator())
        add("Quit Syntax", #selector(NSApplication.terminate(_:)), "q", to: menu)
        return menu
    }

    private static func fileMenu() -> NSMenu {
        let menu = NSMenu(title: "File")
        add("New", #selector(NSDocumentController.newDocument(_:)), "n", to: menu)
        add("New Tab", #selector(NSResponder.newWindowForTab(_:)), "t", to: menu)
        add("Open…", #selector(NSDocumentController.openDocument(_:)), "o", to: menu)
        add("Open Folder…", #selector(SyntaxDocumentController.openFolder(_:)), "o", [.command, .shift], to: menu)
        add("Quick Open…", #selector(EditorWindowController.quickOpen(_:)), "p", to: menu)
        menu.addItem(.separator())
        add("Close", #selector(NSWindow.performClose(_:)), "w", to: menu)
        add("Save…", #selector(NSDocument.save(_:)), "s", to: menu)
        add("Duplicate", #selector(NSDocument.duplicate(_:)), "s", [.command, .shift], to: menu)
        add("Save As…", #selector(NSDocument.saveAs(_:)), "s", [.command, .shift, .option], to: menu).isAlternate = true
        add("Rename…", #selector(NSDocument.rename(_:)), to: menu)
        add("Move To…", #selector(NSDocument.move(_:)), to: menu)
        add("Revert to Saved", #selector(NSDocument.revertToSaved(_:)), to: menu)
        menu.addItem(.separator())
        add("Page Setup…", #selector(NSDocument.runPageLayout(_:)), "p", [.command, .shift], to: menu)
        add("Print…", #selector(NSDocument.printDocument(_:)), "p", [.command, .option], to: menu)
        return menu
    }

    private static func editMenu() -> NSMenu {
        let menu = NSMenu(title: "Edit")
        add("Undo", Selector(("undo:")), "z", to: menu)
        add("Redo", Selector(("redo:")), "z", [.command, .shift], to: menu)
        menu.addItem(.separator())
        add("Cut", #selector(NSText.cut(_:)), "x", to: menu)
        add("Copy", #selector(NSText.copy(_:)), "c", to: menu)
        add("Paste", #selector(NSText.paste(_:)), "v", to: menu)
        add("Delete", #selector(NSText.delete(_:)), to: menu)
        add("Select All", #selector(NSText.selectAll(_:)), "a", to: menu)
        menu.addItem(.separator())
        add(findMenu(), to: menu)
        add("Go to Line…", #selector(EditorViewController.goToLine(_:)), "l", to: menu)
        add("Toggle Comment", #selector(EditorViewController.toggleComment(_:)), "/", to: menu)
        menu.addItem(.separator())
        add(spellingMenu(), to: menu)
        add(transformationsMenu(), to: menu)
        add(speechMenu(), to: menu)
        return menu
    }

    private static func findMenu() -> NSMenu {
        let menu = NSMenu(title: "Find")
        let items: [(String, NSTextFinder.Action, String, NSEvent.ModifierFlags)] = [
            ("Find…", .showFindInterface, "f", .command),
            ("Find and Replace…", .showReplaceInterface, "f", [.command, .option]),
            ("Find Next", .nextMatch, "g", .command),
            ("Find Previous", .previousMatch, "g", [.command, .shift]),
            ("Use Selection for Find", .setSearchString, "e", .command)
        ]
        for (title, action, key, modifiers) in items {
            add(title, #selector(NSResponder.performTextFinderAction(_:)), key, modifiers, to: menu).tag = action.rawValue
        }
        add("Jump to Selection", #selector(NSResponder.centerSelectionInVisibleArea(_:)), "j", to: menu)
        return menu
    }

    private static func spellingMenu() -> NSMenu {
        let menu = NSMenu(title: "Spelling and Grammar")
        add("Show Spelling and Grammar", #selector(NSText.showGuessPanel(_:)), ":", to: menu)
        add("Check Document Now", #selector(NSText.checkSpelling(_:)), ";", to: menu)
        menu.addItem(.separator())
        add("Check Spelling While Typing", #selector(NSTextView.toggleContinuousSpellChecking(_:)), to: menu)
        add("Check Grammar With Spelling", #selector(NSTextView.toggleGrammarChecking(_:)), to: menu)
        return menu
    }

    private static func transformationsMenu() -> NSMenu {
        let menu = NSMenu(title: "Transformations")
        add("Make Upper Case", #selector(NSResponder.uppercaseWord(_:)), to: menu)
        add("Make Lower Case", #selector(NSResponder.lowercaseWord(_:)), to: menu)
        add("Capitalize", #selector(NSResponder.capitalizeWord(_:)), to: menu)
        return menu
    }

    private static func speechMenu() -> NSMenu {
        let menu = NSMenu(title: "Speech")
        add("Start Speaking", #selector(NSTextView.startSpeaking(_:)), to: menu)
        add("Stop Speaking", #selector(NSTextView.stopSpeaking(_:)), to: menu)
        return menu
    }

    /// Changes the look of a page being edited.
    private static func formatMenu() -> NSMenu {
        let menu = NSMenu(title: "Format")
        format(.bold, "b", to: menu)
        format(.italic, "i", to: menu)
        format(.strike, "x", [.command, .shift], to: menu)
        format(.code, "c", [.command, .control], to: menu)
        format(.link, "k", to: menu)
        format(.clearFormatting, "\\", to: menu)
        menu.addItem(.separator())
        for (level, command) in PageCommand.blocks.enumerated() { format(command, "\(level)", [.command, .option], to: menu) }
        format(.quote, "'", [.command, .shift], to: menu)
        format(.codeBlock, "c", [.command, .option], to: menu)
        menu.addItem(.separator())
        format(.bulletList, "8", [.command, .shift], to: menu)
        format(.orderedList, "7", [.command, .shift], to: menu)
        format(.taskList, "9", [.command, .shift], to: menu)
        format(.indent, "]", to: menu)
        format(.outdent, "[", to: menu)
        menu.addItem(.separator())
        let insert = NSMenu(title: "Insert")
        for command in [.image, .table] + PageCommand.inserts { format(command, to: insert) }
        add(insert, to: menu)
        let table = NSMenu(title: "Table")
        for group in [PageCommand.rows, PageCommand.columns, PageCommand.aligns, [.deleteTable]] {
            if table.numberOfItems > 0 { table.addItem(.separator()) }
            for command in group { format(command, to: table) }
        }
        add(table, to: menu)
        return menu
    }

    private static func format(_ command: PageCommand, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command, to menu: NSMenu) {
        add(command.title, #selector(MarkdownPreviewViewController.formatPage(_:)), key, modifiers, to: menu).representedObject = command.rawValue
    }

    private static func viewMenu() -> NSMenu {
        let menu = NSMenu(title: "View")
        add("Show Sidebar", #selector(MainSplitViewController.showOrHideSidebar(_:)), "s", [.command, .control], to: menu)
        add("Show Assistant", #selector(MainSplitViewController.showOrHideAssistant(_:)), "a", [.command, .control], to: menu)
        menu.addItem(.separator())
        add("Edit Page", #selector(MainSplitViewController.togglePageEditing(_:)), "e", [.command, .shift], to: menu)
        add("Wrap Lines", #selector(EditorViewController.toggleWrapLines(_:)), to: menu)
        add("Bigger Text", #selector(EditorViewController.increaseTextSize(_:)), "+", to: menu)
        add("Smaller Text", #selector(EditorViewController.decreaseTextSize(_:)), "-", to: menu)
        add("Default Text Size", #selector(EditorViewController.resetTextSize(_:)), "0", to: menu)
        menu.addItem(.separator())
        add(languageMenu(), to: menu)
        menu.addItem(.separator())
        add("Show Tab Bar", #selector(NSWindow.toggleTabBar(_:)), "t", [.command, .shift], to: menu)
        add("Show All Tabs", #selector(NSWindow.toggleTabOverview(_:)), "\\", [.command, .shift], to: menu)
        menu.addItem(.separator())
        add("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control], to: menu)
        return menu
    }

    private static func languageMenu() -> NSMenu {
        let menu = NSMenu(title: "Language")
        for language in LanguageID.allCases {
            add(language.displayName, #selector(MainSplitViewController.selectLanguage(_:)), to: menu)
                .representedObject = language.rawValue
        }
        return menu
    }

    private static func windowMenu() -> NSMenu {
        let menu = NSMenu(title: "Window")
        add("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m", to: menu)
        add("Zoom", #selector(NSWindow.performZoom(_:)), to: menu)
        menu.addItem(.separator())
        add("Show Previous Tab", #selector(NSWindow.selectPreviousTab(_:)), "\t", [.control, .shift], to: menu)
        add("Show Next Tab", #selector(NSWindow.selectNextTab(_:)), "\t", .control, to: menu)
        add("Move Tab to New Window", #selector(NSWindow.moveTabToNewWindow(_:)), to: menu)
        add("Merge All Windows", #selector(NSWindow.mergeAllWindows(_:)), to: menu)
        menu.addItem(.separator())
        add("Bring All to Front", #selector(NSApplication.arrangeInFront(_:)), to: menu)
        NSApp.windowsMenu = menu
        return menu
    }

    /// macOS puts its search field here, which finds every command by name.
    private static func helpMenu() -> NSMenu {
        let menu = NSMenu(title: "Help")
        NSApp.helpMenu = menu
        return menu
    }

    @discardableResult
    private static func add(
        _ title: String, _ action: Selector, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command, to menu: NSMenu
    ) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        return item
    }

    private static func add(_ submenu: NSMenu, to menu: NSMenu) {
        menu.addItem(withTitle: submenu.title, action: nil, keyEquivalent: "").submenu = submenu
    }
}
