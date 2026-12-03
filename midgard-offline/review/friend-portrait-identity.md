# Friend portrait identity — visual review, not merely unique head IDs

Build #3 (45830866451) produced real screenshots, artifact 15121259950.
All six heads unique, gender corrected and frames stable for 2 seconds. Manual
review rejects likeness: portraits are distinct illustrated designs, while
town bodies are default jobs and gear is empty. Do not change approved portraits
to fit the generic sprites.

| NPC | Portrait identity | Observed hair palette selection |
| --- | --- | --- |
| Mira | long golden hair, violet cleric mitre, white/gold robe | 1 |
| Alden | spiky red hair, silver armor, red scarf | 8 |
| Eira | long violet hair, large violet wizard hat and violet/gold outfit | 2 (muted violet) |
| Elowen | short blonde hair, brown leather, bow | 1 |
| Riku | dark hair, hooded dark cloak | 7 (closest dark brown; black not exact) |
| Mino | brown hair, brown cap, red scarf, cream shirt, pack | 3 |

Kira uses portrait slot 9 in the approved atlas. The portrait shows a violet
ponytail, face mask, violet scarf and dark outfit. Candidate uses the Ninja
female sprite and requests the existing violet palette index; the native
resolver checks the palette on the chosen head and falls back if absent.
The scarf, mask and hairstyle silhouette remain to be matched visually.

Apply only observed palette selections. Native headgear and outfit dyes must be
chosen from actually rendered resources; no speculative key or unrelated body.
Add clothing/hairstyle review sheets. Exact portrait likeness is still false.
If native job/gear resources cannot reproduce the silhouettes, create authored
matched sprites for town AND combat with appropriate directional animation
rather than claiming palette swaps are sufficient. Do not use portrait crops
as map sprites. No recruitment, combat or save changes in this pass.
