# Design Document

## Overview

This feature adds an inline thumbnail preview to the left of every image URL field in the admin product form (`lib/features/admin/presentation/screens/admin_product_form_screen.dart`). The preview is a small reusable stateful widget, `ImageUrlPreview`, driven by the row's `TextEditingController`. It debounces text changes (500 ms), normalizes (trims) the text, accepts only `http`/`https` URLs with a non-empty host, and shows one of four states: placeholder, loading, loaded, error.

Key design decisions:

- **Self-contained widget owns the timer and listener.** `ImageUrlPreview` subscribes to the controller in `initState` and cancels the timer and removes the listener in `dispose`. The form needs no timers, so Requirement 2.4 is satisfied by the widget lifecycle.
- **Pure URL classifier.** Eligibility (empty / valid / invalid) is a top-level pure function, `classifyImageUrl`. It has no Flutter dependency and is the main target for property-based tests.
- **Injectable `ImageProvider` factory.** The widget builds its image from `ImageProvider Function(String url)`, defaulting to `NetworkImage`. Tests inject `MemoryImage`, never-completing, or failing providers, so no real network or `HttpOverrides` is needed. The factory also acts as a precise "fetch started" counter.
- **Rows keyed by controller.** Each URL row uses `ObjectKey(controller)`, so removing a row never re-binds a surviving preview State to a different controller.
- **No data-layer changes.** Validator, `_save`, entity, model and repository are untouched (Requirement 7).

### Findings from the existing code

- `_imageUrlsSection()` builds rows in a `for (int i ...)` loop with no keys. Rows are matched by position, so after `_removeUrlField(i)` Flutter would reuse State objects by index. A stateful preview would then keep its old timer, listener and image against a different controller. Keys are required.
- `_removeUrlField` disposes the controller immediately, before the next frame unmounts the row. `ChangeNotifier.removeListener` is allowed after `dispose`, so the preview's `dispose` can safely remove its listener. The preview captures text in its listener and does not read the controller inside the timer callback.
- `ImagePlaceholder` (`core/widgets/image_placeholder.dart`) already renders a rounded box with icon, custom background/foreground, and a compact mode (icon 24 when size is at most 64). It swallows image errors into a placeholder, so it cannot report Error_State. It is reused for the placeholder and error visuals only, not for the loaded image.
- Theme tokens available: `AppColors.surfaceMuted`, `border`, `textTertiary`, `primary`, `error`, `errorBg`; `AppSpacing.sm`, `xs`; `AppRadius.smAll`.

## Architecture

```mermaid
flowchart LR
    Form[AdminProductFormScreen<br/>_urlControllers] -->|"ObjectKey(controller)"| Row[URL_Field_Row]
    Row --> Preview[ImageUrlPreview]
    Row --> Field[TextFormField]
    Field -- edits --> Ctrl[TextEditingController]
    Ctrl -- listener --> Preview
    Preview --> Classify[classifyImageUrl<br/>pure]
    Preview -->|valid only| Factory[ImageProvider factory<br/>default: NetworkImage]
    Preview --> Visuals[ImagePlaceholder / Image]
```

### State machine of one preview

```mermaid
stateDiagram-v2
    [*] --> Placeholder: initial text empty
    [*] --> Error: initial text invalid
    [*] --> Loading: initial text valid
    Placeholder --> Loading: debounce, valid
    Placeholder --> Error: debounce, invalid
    Loading --> Loaded: first frame
    Loading --> Error: image error
    Loaded --> Placeholder: debounce, empty
    Error --> Placeholder: debounce, empty
    Loaded --> Loading: debounce, different valid URL
    Error --> Loading: debounce, different valid URL
    Loaded --> Error: debounce, invalid
    Placeholder --> Placeholder: debounce, still empty (no-op)
```

Loading, Loaded and Error for a valid URL are driven by `Image` callbacks (`frameBuilder`, `errorBuilder`). Placeholder and "invalid" are decided synchronously by `classifyImageUrl`.

## Components and Interfaces

### 1. URL classification (pure)

File: `lib/features/admin/presentation/widgets/image_url_preview.dart` (top-level, exported for tests).

```dart
/// Result of evaluating the text of a URL field.
sealed class ImageUrlEligibility {
  const ImageUrlEligibility();
}

/// Normalized URL is empty.
class ImageUrlEmpty extends ImageUrlEligibility {
  const ImageUrlEmpty();
}

/// Normalized URL is non-empty but not a Valid_Image_URL.
class ImageUrlInvalid extends ImageUrlEligibility {
  const ImageUrlInvalid();
}

/// Normalized URL is a Valid_Image_URL.
class ImageUrlValid extends ImageUrlEligibility {
  const ImageUrlValid(this.normalized);
  final String normalized; // trimmed text, used as the dedup key
}

/// Removes leading and trailing whitespace.
String normalizeImageUrl(String raw) => raw.trim();

ImageUrlEligibility classifyImageUrl(String raw) {
  final String url = normalizeImageUrl(raw);
  if (url.isEmpty) return const ImageUrlEmpty();
  if (RegExp(r'\s').hasMatch(url)) return const ImageUrlInvalid();
  final Uri? uri = Uri.tryParse(url);
  final bool ok = uri != null &&
      uri.hasScheme &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
  return ok ? ImageUrlValid(url) : const ImageUrlInvalid();
}
```

Notes: `Uri` lower-cases the scheme, so `HTTPS://` is accepted. `https://` and `https:///x` have an empty host and are invalid. `javascript:`, `file:`, `data:`, `ftp:` and scheme-less strings are invalid. `Uri.tryParse` returns null on malformed input, which maps to invalid with no exception.

### 2. `ImageUrlPreview` widget

File: `lib/features/admin/presentation/widgets/image_url_preview.dart`

```dart
typedef ImageProviderFactory = ImageProvider Function(String url);

class ImageUrlPreview extends StatefulWidget {
  const ImageUrlPreview({
    super.key,
    required this.controller,
    this.size = 52,                                  // within 48..56
    this.debounce = const Duration(milliseconds: 500),
    this.imageProviderFactory,                       // default: NetworkImage(url)
  });

  final TextEditingController controller;
  final double size;
  final Duration debounce;
  final ImageProviderFactory? imageProviderFactory;

  @override
  State<ImageUrlPreview> createState() => _ImageUrlPreviewState();
}
```

State fields:

| Field | Purpose |
|---|---|
| `Timer? _timer` | Pending debounce timer. |
| `String _lastSeen` | Last normalized text observed by the listener. Filters out selection-only notifications. |
| `String _committed` | Normalized text the visible state corresponds to. Dedup key. |
| `ImageUrlEligibility _eligibility` | Classification of `_committed`. |
| `ImageProvider? _provider` | Created once per committed valid URL. Not recreated on parent rebuilds. |

Lifecycle:

- `initState`: `_lastSeen = _committed = normalizeImageUrl(controller.text)`. Classify synchronously (no debounce) so edit mode shows previews immediately (Req 5.2, 5.3). If valid, create `_provider` through the factory. Then `controller.addListener(_onChanged)`.
- `_onChanged`: `final String next = normalizeImageUrl(controller.text)`. If `next == _lastSeen`, return (cursor moves and whitespace-only edits do not restart the timer). Otherwise set `_lastSeen = next`, cancel `_timer`, and start `Timer(widget.debounce, () => _commit(next))`. The text is captured at listener time, so the callback never reads a possibly disposed controller.
- `_commit(String next)`: if `!mounted` or `next == _committed`, return (no refetch). Otherwise classify, create or clear `_provider`, set `_committed`, and call `setState`.
- `didUpdateWidget`: if `oldWidget.controller != widget.controller`, remove the listener from the old controller, add one to the new one, cancel the timer, and re-run the initial synchronous evaluation. With controller-keyed rows this is defensive only.
- `dispose`: `_timer?.cancel()`, `widget.controller.removeListener(_onChanged)`, `super.dispose()`.

Build, by state:

| State | Condition | Visual |
|---|---|---|
| Placeholder | `ImageUrlEmpty` | `ImagePlaceholder(icon: Icons.image_outlined, backgroundColor: AppColors.surfaceMuted, foregroundColor: AppColors.textTertiary, borderRadius: AppRadius.smAll, width: size, height: size)` |
| Error (invalid) | `ImageUrlInvalid` | `ImagePlaceholder(icon: Icons.broken_image_outlined, backgroundColor: AppColors.errorBg, foregroundColor: AppColors.error, ...)`. No provider is created. |
| Loading | valid, no frame yet | Same box as Placeholder with `CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary)` of about 20 px |
| Loaded | valid, first frame | `ClipRRect(AppRadius.smAll)` around `Image(image: _provider, fit: BoxFit.cover, width: size, height: size)` |
| Error (fetch) | valid, `errorBuilder` | Same visual as Error (invalid) |

The valid branch is one `Image` widget:

```dart
Image(
  key: ValueKey(_committed),            // new URL gets a fresh image stream
  image: _provider!,
  width: size,
  height: size,
  fit: BoxFit.cover,
  frameBuilder: (context, child, frame, wasSynchronouslyLoaded) =>
      (frame == null && !wasSynchronouslyLoaded) ? _loadingBox() : child,
  errorBuilder: (context, error, stackTrace) => _errorBox(),
)
```

Design note on `loadingBuilder` vs `frameBuilder`: `Image.loadingBuilder` receives progress only for providers that emit chunk events (`NetworkImage`). With injected providers (`MemoryImage`, custom) it never signals "still loading". `frameBuilder` works for every provider, so it is used for the Loading state. Determinate progress is not needed for a 52 px thumbnail.

Memory: pass `cacheWidth` from `size * devicePixelRatio` through `ResizeImage` in the default factory path, so large product photos are not decoded at full size for a thumbnail.

Accessibility: wrap in `Semantics(label: ..., image: true)`, with labels "Image preview", "Loading image preview", "Image preview unavailable". Error is conveyed by icon and color together, not color alone.

Web note: on Flutter web, cross-origin images can fail for CORS reasons even when the URL is valid. The preview then shows Error_State although the product page may still render the image. This is non-blocking by Requirement 7.5 and is accepted.

### 3. Form integration

File: `admin_product_form_screen.dart`, `_imageUrlsSection()` only.

```dart
for (int i = 0; i < _urlControllers.length; i++) ...<Widget>[
  Padding(
    key: ObjectKey(_urlControllers[i]),            // identity of the row = its controller
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ImageUrlPreview(controller: _urlControllers[i]),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: TextFormField(/* unchanged */)),
        if (_urlControllers.length > 1) ...<Widget>[ /* unchanged remove button */ ],
      ],
    ),
  ),
]
```

Changes versus today:

- Add `key: ObjectKey(_urlControllers[i])` on the per-row widget. The key must be on the direct child of the `Column`, which here is the `Padding`.
- Insert `ImageUrlPreview` and a `SizedBox(width: AppSpacing.sm)` as the first Row children.
- `crossAxisAlignment: CrossAxisAlignment.start` keeps the thumbnail pinned to the top when a validation message makes the field taller.
- The hint text, validator (`'Enter image URL'`), keyboard type, add/remove handlers, `_save` and `dispose` stay as they are.

On narrow screens the thumbnail takes about 60 px (52 + 8). The field and remove button remain in the `Expanded` and trailing slots; no overflow is expected at 320 px width.

### Files touched

| File | Change |
|---|---|
| `lib/features/admin/presentation/widgets/image_url_preview.dart` | New: classifier and widget |
| `lib/features/admin/presentation/screens/admin_product_form_screen.dart` | `_imageUrlsSection()` row layout and key |
| `test/features/admin/presentation/widgets/image_url_preview_test.dart` | New |
| `test/features/admin/presentation/screens/admin_product_form_screen_test.dart` | New or extended |

## Data Models

No persistent data model changes. In-memory types:

- `ImageUrlEligibility` (sealed: `ImageUrlEmpty`, `ImageUrlInvalid`, `ImageUrlValid(normalized)`).
- Per-preview State: `_lastSeen`, `_committed`, `_eligibility`, `_provider`, `_timer` (see above).

`AdminProduct`, its model and the repository are not modified. `_save` continues to submit `controller.text.trim()` values that are non-empty.

## Error Handling

| Situation | Behavior |
|---|---|
| Empty text | Placeholder. No request. |
| Non-empty, malformed, wrong scheme, empty host | Error visual immediately after debounce, no request, no exception (`Uri.tryParse`). |
| Network failure, 404, non-image body, decode failure, CORS | `errorBuilder` shows Error visual. Failure does not raise a dialog, does not touch the form validator, and does not disable Save (Req 7.5). |
| Controller disposed by the form while a timer is pending | Widget `dispose` cancels the timer. The timer callback also guards on `mounted`. |
| Timer fires after the widget unmounted | `_commit` returns on `!mounted`. |
| Rapid edits | Each change cancels the previous timer; only the last text is committed. |
| Same URL re-entered (e.g. extra whitespace, or edit and revert within the debounce) | Dedup on `_committed`; no new provider, no refetch. |
| Row removal | Controller-keyed rows keep surviving States intact; the removed State is disposed. |

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system-essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

Reflection: criteria 3.1, 3.4, 3.6, 4.1, 4.2, 4.3, 4.4, 5.2 and 5.3 all reduce to "state is a function of the normalized URL" plus "fetch only for valid URLs", so they are consolidated into Properties 1 and 2. Criteria 2.1 and 2.2 merge into Property 3. Criteria 6.1 and 6.2 merge into Property 6, and 6.3 is covered by Properties 6 and 7.

### Property 1: Classification depends only on the trimmed text

For any string `s` and any whitespace padding `p` and `q`, `classifyImageUrl(p + s + q)` equals `classifyImageUrl(s)`. It returns `ImageUrlEmpty` if and only if `s.trim()` is empty. It returns `ImageUrlValid` if and only if `s.trim()` parses as an absolute URI whose scheme is `http` or `https` and whose host is non-empty, and `s.trim()` contains no whitespace. Otherwise it returns `ImageUrlInvalid`. It never throws.

**Validates: Requirements 3.1, 3.4, 4.1, 4.2, 4.3, 4.4**

### Property 2: Fetch happens only for valid URLs, and the visible state follows the normalized URL

For any URL text that a preview settles on (initial text or text after the debounce elapses), the `ImageProvider` factory is invoked if and only if the text is a Valid_Image_URL. The preview shows Placeholder for empty text, Error for non-empty invalid text, and Loading, then Loaded or Error, for valid text. This holds for pre-filled controllers in edit mode and for edited text, and clearing a previously valid URL returns the preview to Placeholder.

**Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 4.1, 5.2, 5.3**

### Property 3: Debounce coalesces edits

For any sequence of text edits on one controller in which each gap between consecutive edits is less than 500 ms, no state change and no factory call happens before 500 ms after the last edit. At 500 ms after the last edit, the preview reflects the classification of the final normalized text, and the factory has been called at most once, with the final URL.

**Validates: Requirements 2.1, 2.2**

### Property 4: Edits are isolated per row

For any form with several URL rows and any edit applied to one row's controller, the state and factory call count of every other row's preview are unchanged.

**Validates: Requirements 2.3**

### Property 5: Disposal cancels pending work

For any pending debounce (a text change made less than 500 ms ago), removing the row or disposing the form, then letting time pass beyond 500 ms, results in no factory call, no state update and no exception.

**Validates: Requirements 2.4**

### Property 6: Row removal preserves preview-to-controller binding

For any list of 2 to 6 URL texts and any removal index, after removing that row each remaining row's preview state equals the state determined by its own controller's normalized URL, the removed row's preview no longer exists, and the factory is not invoked again for any remaining row.

**Validates: Requirements 6.1, 6.2, 6.3**

### Property 7: Equivalent text does not refetch

For any settled preview showing a valid URL `u`, any edit that yields the same normalized URL (for example adding or removing leading or trailing whitespace, or editing and reverting within the debounce window) leaves the factory call count unchanged.

**Validates: Requirements 2.2, 6.3**

### Property 8: One preview per row

For any number of URL rows from 1 to 6, the form renders exactly that many `ImageUrlPreview` widgets, each to the left of its text field.

**Validates: Requirements 1.1, 1.2**

## Testing Strategy

Dual approach: example-based widget tests for fixed UI facts and scenarios, property-based tests (Glados, already in `dev_dependencies`) for the properties above. Property tests run at least 100 iterations. Each is tagged `Feature: product-image-url-preview, Property N: <title>`. Per the PBT guidelines, rendering and layout facts (thumbnail size, position, colors) use example tests, not PBT.

### Making network images testable

No test touches the network. `ImageUrlPreview` accepts `imageProviderFactory`, and the form accepts an optional pass-through (for form-level tests) with the production default being `NetworkImage`.

Test providers (in a `test/helpers/` file):

- `MemoryImage(kTransparentPng)`: loads successfully (Loaded state).
- A provider backed by a `Completer<ImageInfo>` that never completes: holds the Loading state.
- A provider whose `loadImage` / `resolve` throws: triggers `errorBuilder` (Error state).
- A recording factory wrapper: `List<String> requested` with a call counter. The factory call count is the "fetch started" signal used by Properties 2 to 7.

If a form-level test cannot inject the factory, the fallback is `HttpOverrides.runZoned` with a fake `HttpClient` returning a 1x1 PNG (the standard pattern for `Image.network` in `flutter_test`). The injectable factory is preferred because it is faster and also supports the Loading and Error scenarios.

### Debounce and time

- Widget tests use `testWidgets` with `tester.pump(const Duration(milliseconds: 499))` and `tester.pump(const Duration(milliseconds: 1))` to cross the debounce boundary. The test binding's fake clock drives `Timer`, so no real waiting occurs.
- For pure timer logic without widgets (if extracted), use `fakeAsync` with `async.elapse(...)`.
- Boundary cases: change at t=0, check at 499 ms (nothing), 500 ms (committed); change at t=0 and t=400, check commit at t=900, not t=500.
- Pending timers at test end: each test either elapses the debounce or unmounts the widget (`pumpWidget(SizedBox())`) so no timer is left pending.

### Unit and example tests

`classifyImageUrl` and `normalizeImageUrl` (examples complementing Property 1):

- `''`, `'   '` are empty.
- `'https://example.com/a.png'`, `'http://example.com'`, `'  https://example.com/a.png \n'`, `'HTTPS://Example.com/a.png'` are valid.
- `'example.com/a.png'`, `'ftp://example.com/a.png'`, `'javascript:alert(1)'`, `'file:///etc/passwd'`, `'data:image/png;base64,AAAA'`, `'https://'`, `'https:///a.png'`, `'http://exa mple.com'` are invalid.

`ImageUrlPreview` widget tests:

- Starts in Placeholder when empty and sized between 48 and 56, width equal to height (Req 1.3, 3.1).
- Loading state with the never-completing provider (Req 3.2).
- Loaded state with `MemoryImage`; the `Image` has `fit == BoxFit.cover` (Req 3.3).
- Error state with the failing provider (Req 3.5).
- Invalid URL shows Error and the recording factory has zero calls (Req 3.4).
- Clearing text returns to Placeholder (Req 3.6).
- `dispose` removes the listener and cancels the timer: edit, unmount, pump 1 s, expect no exception and no factory call (Req 2.4).
- Swapping `controller` through `didUpdateWidget` re-subscribes and re-evaluates.

`AdminProductFormScreen` widget tests (with a mocked `AdminProductsCubit`, using `mocktail`/`bloc_test`):

- Add mode: one row, one Placeholder preview (Req 5.1); tapping "Add image URL" appends a Placeholder preview (Req 1.4); preview is to the left of the field (Req 1.2).
- Edit mode with mixed URLs (valid, invalid, empty): valid ones fetch once, invalid ones show Error (Req 5.2, 5.3).
- Remove the first of three rows with distinct valid URLs: the remaining two previews show their own URLs' images and the factory call count does not grow (Req 6.1 to 6.3). This test fails if the `ObjectKey` is removed, which guards the regression.
- Existing validator: submitting an empty URL field still shows `Enter image URL` (Req 7.1).
- Save with a failed preview still submits the trimmed non-empty URL list and shows no dialog (Req 7.2, 7.5).

### Property-based tests

| Property | Generator | Assertion |
|---|---|---|
| 1 | Arbitrary strings mixed with URL-like fragments (scheme, host, path) and arbitrary whitespace padding | Padding invariance, empty / valid / invalid iff-conditions, no throw. Pure Dart, 100+ iterations. |
| 2 | URL texts drawn from valid, invalid-scheme, empty-host, malformed and empty pools | Factory called iff valid; state matches classification after settling. |
| 3 | Lists of (text, gap < 500 ms) edits | No change before the debounce boundary; at most one factory call, with the final URL. |
| 4 | Row count 2 to 6, a random row index and a random new text | Other rows' state and factory counts unchanged. |
| 5 | Random pending text and random dispose path (row removal or form unmount) | No factory call, no exception after 1 s. |
| 6 | Lists of 2 to 6 URL texts and a removal index | Remaining previews match their controllers; factory count unchanged after removal. |
| 7 | A valid URL and a generated whitespace padding or edit-and-revert sequence | Factory count unchanged. |
| 8 | Row count 1 to 6 | Preview count equals row count. |

Widget-level properties use a small number of pumps per iteration and the in-memory providers, so 100 iterations stay fast. Properties 1 and 2's classification half run as pure-Dart Glados tests.

### Not covered by PBT

Layout facts (position, size), colors and icons, the web CORS behavior, and the "entity, model and persistence unchanged" scope requirements (7.3, 7.4) are verified by example tests or code review, not property tests.
