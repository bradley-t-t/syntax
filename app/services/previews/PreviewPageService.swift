import WebKit

/// The empty page that Markdown is shown on, and the web view settings that keep it off the network.
@MainActor
enum PreviewPageService {
    /// The page itself cannot reach this world, and its functions run while page scripts are off.
    static let world = WKContentWorld.world(name: "MarkdownPreview")

    static let contentPolicy = "default-src 'none'; img-src \(LocalImageService.scheme): data:; style-src 'unsafe-inline'"

    /// Throws when the rule list cannot be built, so no page ever loads without it.
    static func configuration(place: PreviewPlaceService) async throws -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(LocalImageService(), forURLScheme: LocalImageService.scheme)
        configuration.userContentController.add(try await networkBlockList())
        configuration.userContentController.add(PreviewLinkService(), contentWorld: world, name: PreviewLinkService.name)
        configuration.userContentController.add(place, contentWorld: world, name: PreviewPlaceService.name)
        configuration.userContentController.addUserScript(
            WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: world)
        )
        return configuration
    }

    static func networkBlockList() async throws -> WKContentRuleList {
        let rules = #"[{"trigger": {"url-filter": "^https?:"}, "action": {"type": "block"}}]"#
        guard let store = WKContentRuleListStore.default(),
              let list = try await store.compileContentRuleList(
                  forIdentifier: "MarkdownPreview", encodedContentRuleList: rules
              )
        else { throw CocoaError(.featureUnsupported) }
        return list
    }

    static let page = """
    <!DOCTYPE html>
    <html>
    <head>
    <meta charset="utf-8">
    <meta http-equiv="Content-Security-Policy" content="\(contentPolicy)">
    <style>
    :root { color-scheme: light dark; \(variables(.light)) }
    @media (prefers-color-scheme: dark) { :root { \(variables(.dark)) } }
    @media (prefers-contrast: more) { :root { \(variables(.lightHighContrast)) } }
    @media (prefers-contrast: more) and (prefers-color-scheme: dark) { :root { \(variables(.darkHighContrast)) } }
    \(style)
    @media print {
      :root { color-scheme: light; \(variables(.light)) }
      main { max-width: none; padding: 0; }
      body::before { display: none; }
      pre { white-space: pre-wrap; }
      pre, img { break-inside: avoid; }
      .together { break-inside: avoid; }
      .together.leads { padding-bottom: 100px; margin-bottom: -100px; }
    }
    </style>
    </head>
    <body><main></main></body>
    </html>
    """

    private static func variables(_ palette: ThemePalette) -> String {
        [
            ("background", palette.background), ("text", palette.text), ("quiet", palette.comment),
            ("fill", palette.currentLine), ("link", palette.function), ("selection", palette.selection),
        ]
        .map { String(format: "--%@: #%06X;", $0.0, $0.1) }
        .joined(separator: " ")
    }

    private static let style = """
    html { background: var(--background); -webkit-text-size-adjust: none; }
    body { margin: 0; color: var(--text); font: 15px/1.6 -apple-system, sans-serif; overflow-wrap: break-word; }
    main { --line: color-mix(in srgb, var(--text) 16%, var(--background));
      box-sizing: border-box; max-width: 700px; margin: 0 auto; padding: 32px clamp(20px, 6vw, 44px) 96px; }
    main > :first-child { margin-top: 0; }
    /* Text fades out under the bars above instead of being cut through. */
    body::before { content: ""; position: fixed; z-index: 1; inset: 0 0 auto; height: 18px; pointer-events: none;
      background: linear-gradient(var(--background) 25%, transparent); }
    @media (prefers-contrast: more) { main { --line: color-mix(in srgb, var(--text) 50%, var(--background)); } }
    ::selection { background: var(--selection); }
    /* The mark on found text shows through. */
    .finding ::selection { background: transparent; }
    p, ul, ol, pre, table, blockquote { margin: 0 0 1em; }

    h1, h2, h3, h4, h5, h6 { margin: 1.8em 0 .5em; font-weight: 650; line-height: 1.25; text-wrap: balance; }
    h1 { font-size: 30px; font-weight: 700; letter-spacing: -.018em; margin-bottom: .6em; }
    h2 { font-size: 22px; letter-spacing: -.012em; }
    h3 { font-size: 18px; letter-spacing: -.006em; }
    h4 { font-size: 15px; }
    h5, h6 { font-size: 13px; color: var(--quiet); }
    :is(h1, h2, h3, h4, h5, h6) + :is(h1, h2, h3, h4, h5, h6) { margin-top: .8em; }

    a[href] { color: var(--link); text-decoration: underline 1px color-mix(in srgb, var(--link) 40%, transparent); text-underline-offset: .18em; }
    a[href]:hover { text-decoration-color: currentColor; }
    strong { font-weight: 650; }
    del { color: var(--quiet); }

    ul, ol { padding-left: 1.6em; }
    li { margin: .3em 0; }
    li > ul, li > ol { margin: .3em 0; }
    li::marker { color: var(--quiet); font-variant-numeric: tabular-nums; }
    li:has(> input), li:has(> p:first-child > input) { list-style: none; }
    input[type=checkbox] { appearance: none; box-sizing: border-box; width: 15px; height: 15px; margin: 0 .5em 0 -1.5em;
      vertical-align: -2px; border: 1.5px solid var(--quiet); border-radius: 4px; }
    input[type=checkbox]:checked { border-color: var(--link); background: var(--link); }
    input[type=checkbox]:checked::before { content: ""; display: block; width: 12px; height: 12px; background: var(--background);
      -webkit-mask: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 12 12'%3E%3Cpath d='M2.8 6.3l2.2 2.2 4.2-5' fill='none' stroke='%23000' stroke-width='1.7' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E"); }

    code { font: .88em/1.5 ui-monospace, monospace; }
    :not(pre) > code { padding: .15em .4em; border-radius: 5px; background: var(--fill); box-shadow: 0 0 0 .5px var(--line); }
    pre { padding: 14px 16px; border-radius: 10px; background: var(--fill); overflow-x: auto; tab-size: 4; }
    pre code { font-size: 13px; }

    blockquote { position: relative; padding-left: 18px; color: var(--quiet); }
    blockquote::before { content: ""; position: absolute; inset: 3px auto 3px 0; width: 3px; border-radius: 2px; background: var(--line); }
    blockquote > :last-child { margin-bottom: 0; }

    table { display: block; width: max-content; max-width: 100%; overflow-x: auto; border-collapse: collapse;
      font-size: 14px; line-height: 1.45; font-variant-numeric: tabular-nums; }
    th, td { padding: 8px 28px 8px 0; border-bottom: 1px solid var(--line); vertical-align: top; }
    th:last-child, td:last-child { padding-right: 0; }
    th { font-weight: 600; border-bottom-color: var(--quiet); }
    th:not([align]) { text-align: left; }

    hr { height: 1px; margin: 2em 0; border: 0; background: var(--line); }
    img { max-width: 100%; height: auto; vertical-align: middle; }
    .picture-box { display: inline-block; vertical-align: middle; box-sizing: border-box; min-width: 48px; min-height: 24px; padding: 3px 9px; border-radius: 6px;
      background: var(--fill); box-shadow: inset 0 0 0 1px var(--line); color: var(--quiet); font-size: 12px; line-height: 18px; }
    @media (max-width: 520px) { th, td { padding-right: 16px; } }
    """

    /// `show` replaces only the blocks that changed, so pictures, selection and scroll place stay put.
    private static let script = """
    const imageScheme = '\(LocalImageService.scheme)';
    const links = webkit.messageHandlers.\(PreviewLinkService.name);
    const place = webkit.messageHandlers.\(PreviewPlaceService.name);

    """ + #"""
    const main = document.querySelector('main');
    let blocks = [];

    // Pictures that did not load, by address.
    const missing = new Set();

    function boxInPlaceOf(image) {
      const box = document.createElement('span');
      box.className = 'picture-box';
      box.textContent = image.alt || 'Image';
      image.replaceWith(box);
      return box;
    }

    // Points a picture on this Mac at the app, and turns any other into a box with its description.
    function placeImage(image) {
      const url = URL.parse(image.getAttribute('src'), document.baseURI);
      if (url?.protocol === 'file:' && !url.host) image.src = imageScheme + '://' + url.pathname;
      else if (url?.protocol !== 'data:') return boxInPlaceOf(image);
      if (!missing.has(image.src)) return;
      // The box stays while the picture is tried again, so a change beside it does not make it flicker.
      const retry = document.importNode(image), box = boxInPlaceOf(image);
      retry.onload = () => {
        missing.delete(retry.src);
        box.replaceWith(retry);
      };
    }

    document.addEventListener('error', event => {
      if (event.target.localName !== 'img') return;
      missing.add(event.target.src);
      boxInPlaceOf(event.target);
    }, true);

    document.addEventListener('click', event => {
      const link = event.target.closest('a[href]');
      if (!link) return;
      event.preventDefault();
      const url = URL.parse(link.href);
      if (url?.hash && url.pathname === location.pathname && url.protocol === location.protocol) {
        scrollToHeading(decodeURIComponent(url.hash.slice(1)));
      } else if (url) {
        links.postMessage(url.href);
      }
    });

    function showFindMark() {
      // A find right after the bar closes starts from the place kept there.
      endClearingFindMark();
      document.documentElement.classList.add('finding');
    }

    // What to select once the mark is gone. After a find that is only the place where the next one starts.
    // Undefined when no mark is being cleared.
    let keptSelection;

    function beginClearingFindMark() {
      const selection = getSelection();
      keptSelection = selection.rangeCount ? selection.getRangeAt(0).cloneRange() : null;
      if (document.documentElement.classList.contains('finding')) keptSelection?.collapse(false);
      document.documentElement.classList.remove('finding');
    }

    function endClearingFindMark() {
      if (keptSelection === undefined) return;
      getSelection().removeAllRanges();
      if (keptSelection) getSelection().addRange(keptSelection);
      keptSelection = undefined;
    }

    document.addEventListener('selectstart', () => document.documentElement.classList.remove('finding'));

    // WebKit ignores `break-after: avoid`, so on paper headings share a box with what follows. A block that never splits
    // goes in the box. Before any other, the box asks for room for a few lines.
    let placeBeforePrint = 0;

    function joinHeadings() {
      separateHeadings();
      placeBeforePrint = scrollY;
      const headings = 'h1, h2, h3, h4, h5, h6';
      for (const heading of [...main.children]) {
        if (!heading.matches(headings) || heading.parentNode !== main) continue;
        const box = document.createElement('div');
        box.className = 'together';
        heading.before(box);
        let next = heading;
        const take = () => {
          while (!next.contains(box.lastChild)) box.append(box.nextSibling);
          next = box.nextElementSibling;
        };
        while (next?.matches(headings)) take();
        if (next?.matches('pre, :has(> img)')) take(); else if (next) box.classList.add('leads');
      }
    }

    function separateHeadings() {
      const boxes = main.querySelectorAll('.together');
      for (const box of boxes) box.replaceWith(...box.childNodes);
      if (boxes.length) scrollTo(0, placeBeforePrint);
    }

    addEventListener('beforeprint', joinHeadings);
    addEventListener('afterprint', separateHeadings);

    function show(html) {
      separateHeadings();
      const template = document.createElement('template');
      template.innerHTML = html;
      // An unsafe address arrives empty, which would lead back to this file.
      for (const link of template.content.querySelectorAll('a[href=""]')) link.removeAttribute('href');
      for (const image of template.content.querySelectorAll('img')) placeImage(image);
      const lines = [...template.content.querySelectorAll('*')].map(element => {
        const position = element.getAttribute('data-sourcepos');
        element.removeAttribute('data-sourcepos');
        return position?.match(/\d+/g).map(Number);
      });

      const old = [...main.children], fresh = [...template.content.children];
      const anchor = scrollY > 0 ? old.findIndex(element => element.getBoundingClientRect().bottom > 0) : -1;
      const anchorTop = old[anchor]?.getBoundingClientRect().top;

      const shorter = Math.min(old.length, fresh.length);
      let head = 0, tail = 0;
      while (head < shorter && old[head].isEqualNode(fresh[head])) head++;
      while (tail < shorter - head && old.at(-1 - tail).isEqualNode(fresh.at(-1 - tail))) tail++;
      const following = tail ? old.at(-tail) : null;
      for (const element of old.slice(head, old.length - tail)) element.remove();
      // Moving the blocks of a long file one at a time takes seconds.
      if (!old.length) main.append(template.content);
      else for (const element of fresh.slice(head, fresh.length - tail)) main.insertBefore(element, following);

      // Both trees now have the same elements in the same order.
      blocks = [...main.querySelectorAll('*')].flatMap((element, index) =>
        lines[index] ? [{ element, start: lines[index][0], end: lines[index][2] }] : []);

      if (anchor >= 0) {
        const element = old[anchor].isConnected ? old[anchor] : main.children[anchor];
        if (element) scrollBy(0, element.getBoundingClientRect().top - anchorTop);
      }
    }

    function scrollToLine(line) {
      let low = 0, high = blocks.length;
      while (low < high) {
        const middle = (low + high) >> 1;
        if (blocks[middle].start <= line) low = middle + 1; else high = middle;
      }
      const block = blocks[low - 1], next = blocks[low];
      if (line <= 1 || !block) return scrollTo(0, 0);
      const box = block.element.getBoundingClientRect();
      let top = box.bottom;
      if (line < block.end + 1) {
        top = box.top + box.height * (line - block.start) / (block.end - block.start + 1);
      } else if (next) {
        top += (next.element.getBoundingClientRect().top - box.bottom) * (line - block.end) / (next.start - block.end);
      }
      scrollTo(0, scrollY + top - 16);
    }

    // The line `scrollToLine` would need to bring the page back here.
    function lineAtTop() {
      if (scrollY <= 0) return 1;
      let block, box;
      for (const next of blocks) {
        const nextBox = next.element.getBoundingClientRect();
        if (nextBox.top > 17) break;
        [block, box] = [next, nextBox];
      }
      if (!block) return 1;
      const part = box.height ? Math.min((16 - box.top) / box.height, .999) : 0;
      return block.start + Math.max(part, 0) * (block.end - block.start + 1);
    }

    document.addEventListener('scrollend', () => place.postMessage(lineAtTop()));

    function scrollToHeading(name) {
      const seen = {};
      for (const heading of main.querySelectorAll('h1, h2, h3, h4, h5, h6')) {
        let slug = heading.textContent.trim().toLowerCase().replace(/[^\p{L}\p{N}\s_-]/gu, '').replace(/\s/g, '-');
        const count = seen[slug] = (seen[slug] ?? -1) + 1;
        if (count) slug += '-' + count;
        if (slug === name.toLowerCase()) return heading.scrollIntoView();
      }
    }

    Object.assign(globalThis, { show, scrollToLine, showFindMark, beginClearingFindMark, endClearingFindMark });
    """#
}
