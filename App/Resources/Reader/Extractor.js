// hjkl reader extractor. Runs in an isolated content world of a hidden web view, after
// Mozilla's Readability.js (loaded before this file). It finds the article on the loaded page
// and turns it into a flat list of blocks that the app paginates natively. The JSON shape
// matches `ReaderDocument` in Sources/HjklCore/ReaderDocument.swift.
//
// Nothing here sends data anywhere: the page is loaded like in a browser, and the result goes
// back to the app as the return value of `hjklExtract()`.

function hjklExtract() {
  const metaContent = (selector) => {
    const element = document.querySelector(selector);
    return element ? element.getAttribute("content") : null;
  };
  const absolute = (value) => {
    if (!value) {
      return null;
    }
    try {
      return new URL(value, document.baseURI).href;
    } catch (error) {
      return null;
    }
  };

  const leadImage = absolute(
    metaContent('meta[property="og:image"]') ||
      metaContent('meta[name="twitter:image"]'),
  );

  // Sizes of the images the page has already loaded. Badges and icons often have no width or
  // height attributes, but their loaded size shows that they are small. Only a hint: images
  // that are not loaded yet are kept.
  const loadedSizes = new Map();
  try {
    for (const img of Array.from(document.images)) {
      if (img.complete && img.naturalWidth > 0) {
        const size = { width: img.naturalWidth, height: img.naturalHeight };
        loadedSizes.set(img.src, size);
        if (img.currentSrc) {
          loadedSizes.set(img.currentSrc, size);
        }
      }
    }
  } catch (error) {
    loadedSizes.clear();
  }

  const article = new Readability(document.cloneNode(true), {
    charThreshold: 300,
  }).parse();
  if (!article || !article.content) {
    return null;
  }

  // DOMParser builds an inert document: no scripts run and no images load.
  const parsed = new DOMParser().parseFromString(article.content, "text/html");
  const blocks = [];
  const maxBlocks = 800;

  const BLOCK_TAGS = new Set([
    "P",
    "H1",
    "H2",
    "H3",
    "H4",
    "H5",
    "H6",
    "BLOCKQUOTE",
    "PRE",
    "UL",
    "OL",
    "LI",
    "FIGURE",
    "IMG",
    "PICTURE",
    "TABLE",
    "DIV",
    "SECTION",
    "ARTICLE",
    "MAIN",
    "HEADER",
    "FOOTER",
    "ASIDE",
    "HR",
    "DL",
    "DT",
    "DD",
    "FIGCAPTION",
    "VIDEO",
    "IFRAME",
    "FORM",
    "NAV",
  ]);
  const SKIP_TAGS = new Set([
    "SCRIPT",
    "STYLE",
    "NOSCRIPT",
    "VIDEO",
    "IFRAME",
    "FORM",
    "NAV",
    "BUTTON",
    "SVG",
    "HR",
  ]);

  // Elements in the SVG namespace report lower-case tag names ("svg", "style", "title").
  const tagOf = (element) => element.tagName.toUpperCase();

  // A width or height attribute in pixels, or 0 when it says nothing about the size in
  // pixels ("100%", "auto", missing).
  const pixels = (value) =>
    /^\s*\d+(\.\d+)?\s*(px)?\s*$/i.test(value || "") ? parseInt(value, 10) : 0;

  const push = (block) => {
    if (blocks.length < maxBlocks) {
      blocks.push(block);
    }
  };

  // Inline content of an element as styled runs. Images found inline are collected separately.
  const inlineRuns = (root, images) => {
    const runs = [];
    const visit = (node, style) => {
      if (node.nodeType === Node.TEXT_NODE) {
        const text = node.textContent.replace(/\s+/g, " ");
        if (text) {
          runs.push({
            text,
            bold: style.bold,
            italic: style.italic,
            code: style.code,
            link: style.link,
          });
        }
        return;
      }
      if (node.nodeType !== Node.ELEMENT_NODE) {
        return;
      }
      const tag = tagOf(node);
      if (SKIP_TAGS.has(tag)) {
        return;
      }
      if (tag === "BR") {
        runs.push({ text: "\n" });
        return;
      }
      if (tag === "IMG") {
        images.push(node);
        return;
      }
      if (tag === "UL" || tag === "OL") {
        return;
      }
      const next = Object.assign({}, style);
      if (tag === "STRONG" || tag === "B") {
        next.bold = true;
      }
      if (tag === "EM" || tag === "I" || tag === "CITE") {
        next.italic = true;
      }
      if (tag === "CODE" || tag === "KBD" || tag === "SAMP" || tag === "TT") {
        next.code = true;
      }
      if (tag === "A" && node.getAttribute("href")) {
        next.link = absolute(node.getAttribute("href"));
      }
      node.childNodes.forEach((child) => visit(child, next));
    };
    visit(root, { bold: false, italic: false, code: false, link: null });
    // Trim the edges and drop empty runs.
    while (runs.length && !runs[0].text.trim()) {
      runs.shift();
    }
    while (runs.length && !runs[runs.length - 1].text.trim()) {
      runs.pop();
    }
    if (runs.length) {
      runs[0].text = runs[0].text.replace(/^\s+/, "");
      runs[runs.length - 1].text = runs[runs.length - 1].text.replace(
        /\s+$/,
        "",
      );
    }
    return runs;
  };

  const imageBlock = (img, caption) => {
    const src = absolute(
      img.getAttribute("src") || img.getAttribute("data-src"),
    );
    if (!src || src.startsWith("data:")) {
      return;
    }
    const width = pixels(img.getAttribute("width"));
    const height = pixels(img.getAttribute("height"));
    if ((width && width < 120) || (height && height < 120)) {
      return; // icons, avatars, tracking pixels
    }
    const loaded = loadedSizes.get(src);
    if (loaded && (loaded.width < 120 || loaded.height < 120)) {
      return; // small once loaded: badges and icons without size attributes
    }
    push({
      kind: "image",
      src,
      alt: caption || img.getAttribute("alt") || null,
    });
  };

  const textBlock = (kind, element, level) => {
    const images = [];
    const runs = inlineRuns(element, images);
    if (runs.length) {
      push({ kind, level: level || null, runs });
    }
    images.forEach((img) => imageBlock(img));
  };

  const walk = (container, listLevel) => {
    let loose = document.createElement("span");
    const flushLoose = () => {
      if (loose.childNodes.length) {
        textBlock("paragraph", loose);
        loose = document.createElement("span");
      }
    };

    Array.from(container.childNodes).forEach((node) => {
      const tag = node.nodeType === Node.ELEMENT_NODE ? tagOf(node) : null;
      if (!tag || !BLOCK_TAGS.has(tag)) {
        loose.appendChild(node.cloneNode(true));
        return;
      }
      flushLoose();
      if (SKIP_TAGS.has(tag)) {
        return;
      }
      if (/^H[1-6]$/.test(tag)) {
        textBlock("heading", node, parseInt(tag.substring(1), 10));
      } else if (
        tag === "P" ||
        tag === "DT" ||
        tag === "DD" ||
        tag === "FIGCAPTION"
      ) {
        textBlock("paragraph", node);
      } else if (tag === "BLOCKQUOTE") {
        const paragraphs = node.querySelectorAll("p");
        if (paragraphs.length) {
          paragraphs.forEach((p) => textBlock("quote", p));
        } else {
          textBlock("quote", node);
        }
      } else if (tag === "PRE") {
        const code = node.textContent.replace(/\s+$/, "");
        if (code.trim()) {
          push({ kind: "code", runs: [{ text: code, code: true }] });
        }
      } else if (tag === "UL" || tag === "OL") {
        Array.from(node.children).forEach((item) => {
          if (tagOf(item) !== "LI") {
            return;
          }
          textBlock("listItem", item, listLevel + 1);
          item
            .querySelectorAll(":scope > ul, :scope > ol")
            .forEach((nested) => {
              const wrapper = document.createElement("div");
              wrapper.appendChild(nested.cloneNode(true));
              walk(wrapper, listLevel + 1);
            });
        });
      } else if (tag === "LI") {
        textBlock("listItem", node, listLevel + 1);
      } else if (tag === "IMG") {
        imageBlock(node);
      } else if (tag === "FIGURE" || tag === "PICTURE") {
        const img = node.querySelector("img");
        const caption = node.querySelector("figcaption");
        if (img) {
          imageBlock(
            img,
            caption ? caption.textContent.replace(/\s+/g, " ").trim() : null,
          );
        }
      } else if (tag === "TABLE") {
        node.querySelectorAll("tr").forEach((row) => {
          const cells = Array.from(row.children).map((cell) =>
            cell.textContent.replace(/\s+/g, " ").trim(),
          );
          const text = cells.filter((cell) => cell).join(" · ");
          if (text) {
            push({ kind: "paragraph", runs: [{ text }] });
          }
        });
      } else {
        walk(node, listLevel);
      }
    });
    flushLoose();
  };

  walk(parsed.body, 0);

  return JSON.stringify({
    title: article.title || null,
    byline: article.byline || null,
    siteName: article.siteName || null,
    excerpt: article.excerpt || null,
    leadImage,
    blocks,
  });
}
