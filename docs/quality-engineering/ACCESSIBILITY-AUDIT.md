# Accessibility Audit — IntelliAttend Parent

## Baseline (verified from code)

### Text scaling
- Most text uses `TextStyle` with explicit `fontSize`; some use `MediaQuery` text scale implicitly (Flutter default). Verify no overflow at 200% scale.
- Trip Timeline: status pill and chips use `maxLines: 1` + ellipsis to survive scaling.

### Color contrast
- Dark mode uses near-black bg + white text; teal accent `#2DD4BF` on dark surfaces — verify contrast (WCAG AA).
- Light mode: dark text on white surfaces.

### Touch targets
- Buttons use `OutlinedButton`/`FilledButton` with vertical padding ≥ 10–12. Verify ≥ 48×48 dp.

### Screen reader
- `Semantics` labels not widely added; icons have `tooltip` in some places (AppBar). Verify full coverage.
- Map markers are decorative — verify not announced as noise.

### Reduced motion
- Pulse animation + page transitions; verify `MediaQuery.disableAnimations` respected (not currently checked).

### Safe areas
- `SafeArea` used in pending screen; `MediaQuery.paddingOf(context).top` used in dashboard. Verify all screens.

### Dynamic Type (iOS)
- Not specifically handled; relies on Flutter default text scaling.

## Gaps
1. Add `Semantics` labels to icon-only buttons.
2. Respect reduced-motion setting.
3. Test at 200% font scale on small device.
4. Verify contrast ratios for teal on dark/light.

## Status
Baseline from code inspection. Accessibility testing not performed.