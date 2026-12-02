---
name: "PT IndoPack Lestari — Modern Bento Design System"
description: "Modern Bento & Soft-Pill Enterprise UI system for PT IndoPack Lestari (Industrial Cup & Rotary Screen Printing ERP) in Bahasa Indonesia."
---

## Overview

The **PT IndoPack Lestari Modern Bento & Soft-Pill Enterprise** design system unifies industrial manufacturing clarity with consumer-grade mobile polish. Built for daily factory operations, executive financial oversight, and rapid data entry on `390×844px` mobile viewports, it pairs a warm alabaster canvas (`#F6F6F4`) with crisp white Bento cards (`20px–24px` corners), subtle `1px` hairline borders, cutout notches, stacked bank wallet cards, and a floating pill bottom navigation bar.

The visual personality is **decisive, trustworthy, and tactile**: high-contrast **IndoPack Crimson (`#9B0B24`)** anchors the primary hero equity card, active navigation pill, and primary CTAs; **Obsidian Charcoal (`#18181B`)** grounds titles, secondary action pills, and expense bars; **Safety Emerald (`#0D8A4E`)** signals positive cashflow and paid statuses; and **Warm Amber (`#D97706`)** highlights pending authorizations and due-date alerts.

## Colors

Brand colors are preserved verbatim from PT IndoPack Lestari's corporate identity. Neutral surfaces use warm alabaster (`#F6F6F4`) and pure white (`#FFFFFF`) so cards appear to float gently without harsh gray contrast. Semantic colors (`success`, `warning`, `info`) are reserved strictly for financial direction and operational state.

```yaml
colors:
  primary: "#9B0B24"
  on-primary: "#FFFFFF"
  primary-deep: "#6B0718"
  primary-container: "#FEF2F2"
  on-primary-container: "#9B0B24"
  obsidian: "#18181B"
  on-obsidian: "#FFFFFF"
  surface-canvas: "#E8ECF2"
  surface: "#FFFFFF"
  surface-subtle: "#F3F5F8"
  surface-input: "#F3F5F8"
  on-surface: "#18181B"
  on-surface-muted: "#52525B"
  border-hairline: "#D5DCE4"
  border-input: "#D5DCE4"
  success: "#0D8A4E"
  on-success: "#090909"
  success-container: "#ECFDF3"
  on-success-container: "#065F46"
  success-light: "#6EE7B7"
  warning: "#D97706"
  on-warning: "#2A2A2A"
  warning-container: "#FEF3C7"
  on-warning-container: "#92400E"
  info: "#2563EB"
  info-container: "#EFF6FF"
  bank-bca: "#0060AF"
  bank-mandiri: "#003D79"
  bank-mandiri-gold: "#FFB81C"
  bank-bri: "#00529C"
  surface-stone: "#E8ECF2"
  surface-stone-track: "#E2E8F0"
  surface-stone-soft: "#F3F5F8"
  border-stone: "#D5DCE4"
  border-stone-dashed: "#CBD5E1"
  stub-cream: "#F3F5F8"
  stub-rose: "#FDF2F4"
  stub-mint: "#F0FDF4"
  surface-platinum: "#E8ECF2"
  surface-ice: "#F3F5F8"
  surface-slate-peek: "#E2E8F0"
  border-platinum: "#D5DCE4"
  border-platinum-dashed: "#CBD5E1"
```

## Typography

All typography uses clean, standard sans-serif Google Fonts — **`Plus Jakarta Sans`** (Bold/SemiBold) for titles, greetings, and KPI figures, and **`Inter`** (Regular/Medium/SemiBold) for labels, form inputs, and metadata. **Monospace fonts are strictly forbidden.** All financial figures (`Rp`), percentages, quantities, and Indonesian dates (`DD-MM-YYYY`) use `tabular-nums` (`tnum`) so columns and stacked metrics align cleanly.

```yaml
typography:
  display-hero:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 28px
    fontWeight: 700
    lineHeight: 34px
    letterSpacing: -0.5px
    fontFeature: "tnum"
  headline-lg:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 22px
    fontWeight: 700
    lineHeight: 28px
    letterSpacing: -0.3px
    fontFeature: "tnum"
  headline-md:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 18px
    fontWeight: 700
    lineHeight: 24px
    letterSpacing: -0.2px
    fontFeature: "tnum"
  title-md:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 16px
    fontWeight: 700
    lineHeight: 22px
    letterSpacing: -0.2px
    fontFeature: "tnum"
  title-sm:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 14px
    fontWeight: 600
    lineHeight: 20px
    letterSpacing: -0.1px
    fontFeature: "tnum"
  body-md:
    fontFamily: "Inter"
    fontSize: 14px
    fontWeight: 500
    lineHeight: 20px
    letterSpacing: 0px
  body-sm:
    fontFamily: "Inter"
    fontSize: 12px
    fontWeight: 400
    lineHeight: 16px
    letterSpacing: 0px
  label-lg:
    fontFamily: "Inter"
    fontSize: 13px
    fontWeight: 600
    lineHeight: 18px
    letterSpacing: 0px
  label-md:
    fontFamily: "Inter"
    fontSize: 12px
    fontWeight: 500
    lineHeight: 16px
    letterSpacing: 0px
    fontFeature: "tnum"
  label-sm:
    fontFamily: "Inter"
    fontSize: 11px
    fontWeight: 600
    lineHeight: 14px
    letterSpacing: 0px
    fontFeature: "tnum"
```

## Layout & Spacing

Mobile screens target a `390×844px` viewport with `16px` horizontal page margins and a `12px–16px` vertical Bento rhythm. Multi-column KPI grids and cashflow comparison cards use strict CSS Grid (`grid-cols-2`) with `12px` gutters and equal-height rows (`items-stretch`). Content beneath the floating pill bottom navigation reserves `96px` of bottom padding so no card is obscured.

```yaml
spacing:
  xs: 4px
  sm: 8px
  md: 12px
  lg: 16px
  xl: 20px
  2xl: 24px
  3xl: 32px
  page-margin: 16px
```

## Elevation & Depth

Cards sit on the `#F6F6F4` Warm Alabaster canvas with a crisp `1px solid #EBEAE6` hairline border and a soft diffused ambient shadow (`0 6px 16px rgba(24, 24, 27, 0.04)`). The floating pill bottom navigation uses a slightly deeper shadow (`0 10px 28px rgba(24, 24, 27, 0.10)`) to separate it from scrolling Bento cards beneath. Backdrop blur and glassmorphism are avoided on content cards to keep numbers razor-sharp.

## Shapes

The Modern Bento & Soft-Pill aesthetic relies on generous, consistent corner radii: `20px–24px` for Bento cards and the hero equity card, `28px` for the centered login card and bottom sheets, `14px` for form inputs and period selector pills, `16px` for primary CTA buttons and alert strips, `32px` for the floating bottom navigation bar, and `9999px` for status pills, icon badges, and rounded pill chart bars.

```yaml
rounded:
  sm: 8px
  DEFAULT: 12px
  md: 14px
  lg: 16px
  xl: 20px
  2xl: 22px
  3xl: 24px
  card-auth: 28px
  pill: 32px
  full: 9999px
```

## Motion & Micro-interaction

Interactions feel crisp and immediate: button presses and pill switches respond within `120ms`, while dropdowns and bottom sheets enter smoothly over `220ms` with a decelerating curve. Decorative looping animations are never used.

```yaml
motion:
  state-change:
    duration: 120ms
    delay: 0ms
    timingFunction: ease-out
  surface-enter:
    duration: 220ms
    delay: 0ms
    timingFunction: cubic-bezier(0.2, 0, 0, 1)
  surface-exit:
    duration: 150ms
    delay: 0ms
    timingFunction: cubic-bezier(0.3, 0, 1, 1)
```

## Voice & Content Strategy

All interface copy is written in clear, direct **Indonesian (Bahasa Indonesia)** tailored to PT IndoPack Lestari's industrial cup & rotary screen printing operations:

- **Tone:** Professional, operational, and concise. Action buttons use clear verbs (`Masuk ke Sistem`, `Periksa`, `+ Catat Kas`).
- **Formatting:** Currency uses `Rp` with dot thousand separators (`Rp 1.482.500.000`) and single-line `tabular-nums` alignment; dates strictly follow `DD-MM-YYYY` (`30-11-2026`).
- **Restraint:** Zero ellipsis truncation (`...`) on primary KPI figures or titles, zero emojis on buttons, and zero monospace fonts.

## Components

Component implementations live as individual HTML sticker sheet files in
`components/`. Each file contains the canonical, styled HTML components with
`<!-- COMPONENT: name -->` comment markers. Read each file before use.

- **Badge** → `@components/badge.html` — `badge-numeric`, `badge-dot`
- **Button** → `@components/button.html` — `button-primary`, `button-icon`, `button-with-icon`
- **Card** → `@components/card.html` — `card-elevated`, `card-action`, `card-interactive`, `card-interactive-2`
- **Input Field** → `@components/input-field.html` — `input-field-text`, `input-field-icon`
- **Tabs** → `@components/tabs.html` — `tabs-horizontal`, `tabs-with-icon`
