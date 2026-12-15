# Localized native illustrations

Each illustration is one self-contained SVG, including English text, fonts, positions,
alignment, clipping, and optional `data-max-width` / `data-min-font-size` fit rules.
`data-i18n` is a stable text identifier. The build-time compiler preserves it in shared drawing instructions. The app resolves the default English value
through its string table; tests can supply strings by identifier. No translated asset
copies or native text overlays are required. Embedded JPEG window content is allowed;
frames, icons, switchers, and text remain vector artwork.

Repeated images and geometry are shared through local definitions and references within
each SVG. References must resolve to an existing ID, and an SVG must not repeat an embedded
JPEG payload. Native rendering of shared images must match inline images, including translated
and scaled placements inside clips. Photos are cropped and sized offline for their largest
native view at Retina density; `data-raster-width` records that scene-wide pixel budget.
The runtime loader does not preprocess or resize embedded JPEG data.

`scripts/assets/compile_illustrations.py` compiles the supported SVG subset into a binary
property list and separate, content-addressed JPEGs. It shares identical drawing nodes,
paths, gradients and JPEGs across all illustrations. Unsupported drawing features and
external resources fail compilation instead of silently disappearing. `--check` verifies
that the checked-in native resources still match the canonical SVGs; the local build and
test entry points run it. SVG authoring files are not copied into the application bundle.

`IllustrationDrawer` decodes the instructions once, creates reusable Core Graphics paths,
gradients and JPEG images, and prepares Core Text lines for each localized image. Drawing
replays those objects through NSCustomImageRep, preserving vector scaling at the requested
size. It does not load SVG, PDF, WebKit, or rasterize a complete illustration resource.
The app targets macOS 12.0. The renderer was tested on 12.7.6, 13.7.4 and 27.0.1; this does
not establish testing on 12.0 or Intel. The pre-12.3 permission-capture fallback is retained.

Translated strings are literal Core Text content. Fit rules shrink to the source's minimum
font size, then truncate at a Swift Character boundary with an ellipsis. The same font is
used for measuring and drawing. Font fallback and Unicode shaping remain native. Zero
kerning and centered offsets based on the floored half-width of the glyph outline bounds
preserve the approved native SVG placement. A 116-case pixel comparison covers light/dark,
long text and Arabic.

Optional `data-rtl-transform` values move comparison groups and reverse their arrow without
mirroring window contents. `data-dark-fill` changes only declared text colors. Both are
compiled from the artwork, not hardcoded per illustration in Swift. Prepared images are
cached by bundle, resource, locale, appearance, direction and text overrides, bounded at
48 entries. Shared drawer caches are bounded at four bundles. Drawing an existing image
does not repeat string substitution or fitting. Illustrations stay outside switcher input.

Settings appearance cards, style previews, and permission scenes use these resources. The
rabbit and app and menu icons are separate assets. Interactive keycaps, success ticks, speech
bubbles, and ordinary controls use AppKit views. Illustration text overrides participate in
the image cache key.

The compiler rejects unsupported SVG features and external resources. Each illustration
uses native vector drawing for its scene, and illustration text remains localizable.
