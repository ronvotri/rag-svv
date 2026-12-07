# W47-04 — Web heart glyph hotfix

Owner screenshot 2026-12-07: Web Friend Journal shows missing-glyph boxes instead of empty hearts; installed client renders correctly. Production W47-03 is 88f1785 / Web Publish #50. Root cause in authored presentation: Unicode U+2665/U+2661 rely on font fallback, which is not reliable in the Web export.

- Render ten small inline SVG textures only on Web, filled/outline, with unchanged numeric count. Both SVGs are authored and copied into disposable projects by the journal installer; all-resources export includes imported textures. If resources cannot be found, show the numeric count rather than broken glyphs.
- Native display, save schema, points, milestones and recruitment unchanged. Do not bump the native sequence or rebuild PC/Android solely for this bug.
- Add all-level count/clamp fixture checks and actual RichTextLabel/texture import checks in the integrated candidate, including 0/2/5/10 hearts. The Web export requires the new w47_web_heart_icons marker. This is native rendering of the Web markup, not a claim of manual browser visual acceptance.
- Keep existing Web namespace and production gates; after publish verify deployed commit and ask owner to visually recheck Web. No native stable promotion.
