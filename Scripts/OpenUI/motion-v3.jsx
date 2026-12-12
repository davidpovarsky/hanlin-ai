import { defineComponent, action, reactive } from '@openuidev/react-lang';
import { z } from 'zod';

// The original HoldToConfirmButton owns its temporary press/fill/checkmark.
// Its fixed upstream default is 1.2 seconds; action() retains the existing
// parser/action contract. The adapter separately rejects a missing action.
export const motionHoldConfirmProps = z.object({
  label: z.string().min(1).max(160),
  hint: z.string().min(1).max(160),
  action: action(),
});

// The same original Zod schema is used by registration and invalid-input tests.
export const motionScratchProps = z.object({
  name: z.string().min(1).max(80),
  label: z.string().min(1).max(160),
  answer: z.string().min(1).max(1000),
  defaultValue: z.boolean().optional(),
  value: reactive(z.boolean().optional()),
});

export const motionPullCordProps = z.object({
  name: z.string().min(1).max(80),
  label: z.string().min(1).max(160),
  onLabel: z.string().min(1).max(80),
  offLabel: z.string().min(1).max(80),
  defaultValue: z.boolean().optional(),
  value: reactive(z.boolean().optional()),
});


// This reuses the existing MotionParallaxPhotos image-array and height bounds.
// Nonempty localized alt text gives each real image a usable accessible name.
export const motionLoopGalleryProps = z.object({
  items: z.array(z.object({
    id: z.string().min(1).max(80),
    src: z.string().url().max(2048),
    alt: z.string().min(1).max(160),
  })).min(1).max(10),
  height: z.number().min(140).max(360).optional(),
});

// The original two handles share one ordered numeric pair in the existing
// field owner. Native validation also checks ordering and live bounds.
export const motionRangeProps = z.object({
  name: z.string().min(1).max(80),
  label: z.string().min(1).max(160),
  lowerLabel: z.string().min(1).max(80),
  upperLabel: z.string().min(1).max(80),
  minimum: z.number(),
  maximum: z.number(),
  defaultValue: z.array(z.number()).length(2),
  step: z.number().positive().optional(),
  value: reactive(z.array(z.number()).length(2).optional()),
});

// One finite scalar belongs to the same existing reactive/form field owner.
// Native validation also checks increasing bounds and the evaluated live value.
export const motionVerticalSliderProps = z.object({
  name: z.string().min(1).max(80),
  label: z.string().min(1).max(160),
  minimum: z.number(),
  maximum: z.number(),
  defaultValue: z.number(),
  step: z.number().positive().optional(),
  value: reactive(z.number().optional()),
});

// One finite [x, y] pair belongs to the existing field owner. Native validation
// checks each independent axis, increasing bounds and evaluated live values.
export const motionPointProps = z.object({
  name: z.string().min(1).max(80),
  label: z.string().min(1).max(160),
  xLabel: z.string().min(1).max(80),
  yLabel: z.string().min(1).max(80),
  increaseYLabel: z.string().min(1).max(80),
  decreaseYLabel: z.string().min(1).max(80),
  xMinimum: z.number(),
  xMaximum: z.number(),
  yMinimum: z.number(),
  yMaximum: z.number(),
  defaultValue: z.array(z.number()).length(2),
  xStep: z.number().positive().optional(),
  yStep: z.number().positive().optional(),
  value: reactive(z.array(z.number()).length(2).optional()),
});

// Stable item IDs and one complete ordered-ID array use the original field
// owner. Native validation also requires unique IDs and an exact permutation.
// Empty and single-item collections retain the original component behavior.
export const motionReorderProps = z.object({
  name: z.string().min(1).max(80),
  label: z.string().min(1).max(160),
  positionLabel: z.string().min(1).max(80),
  moveEarlierLabel: z.string().min(1).max(80),
  moveLaterLabel: z.string().min(1).max(80),
  items: z.array(z.object({
    id: z.string().min(1).max(80),
    label: z.string().min(1).max(160),
  })),
  defaultValue: z.array(z.string().min(1).max(80)),
  value: reactive(z.array(z.string().min(1).max(80)).optional()),
});

// Original scroll-derived progress over bounded plain text. The reader owns
// only its native scroll offset; it has no application field or action.
export const motionReadingProgressProps = z.object({
  // The pinned Zod 4.6.7 max check counts Unicode code points. Keep its
  // documented max plus the same UTF-16 unit bound used by the native view.
  label: z.string().min(1).max(160)
    .refine(value => value.length <= 160, { message: 'Label exceeds 160 UTF-16 code units' }),
  paragraphs: z.array(z.string().min(1).max(800)
    .refine(value => value.length <= 800, { message: 'Paragraph exceeds 800 UTF-16 code units' }))
    .min(1).max(16),
  height: z.number().min(120).max(480).optional(),
});

// Original stacking effect over a live, bounded plain-text deck. Stable IDs
// preserve native card identity through the existing data owner; no field or
// selected-card action is registered. Explicit length checks use UTF-16 units.
export const motionStackingCardsProps = z.object({
  label: z.string().min(1).max(160)
    .refine(value => value.length <= 160, { message: 'Label exceeds 160 UTF-16 code units' }),
  cards: z.array(z.object({
    id: z.string().min(1).max(80)
      .refine(value => value.length <= 80, { message: 'Card ID exceeds 80 UTF-16 code units' }),
    title: z.string().min(1).max(160)
      .refine(value => value.length <= 160, { message: 'Card title exceeds 160 UTF-16 code units' }),
    body: z.string().min(1).max(1000)
      .refine(value => value.length <= 1000, { message: 'Card body exceeds 1000 UTF-16 code units' }),
  })).min(1).max(12)
    .refine(cards => new Set(cards.map(card => card.id)).size === cards.length,
      { message: 'Card IDs must be unique' }),
  height: z.number().min(120).max(480).optional(),
});

// Native-only registration over the original parser and reactive store.
// LiquidToggleStyle remains the provenance-pinned SwiftUI implementation.
export const motionV3Definitions = [
  defineComponent({
    name: 'MotionToggle',
    description: 'Original MotionLibrary Liquid Toggle for a real Boolean preference. Supply a visible localized label. The default is false; a bound or stored false remains false. Uses the existing local reactive value and host action rules.',
    props: z.object({
      name: z.string().min(1).max(80),
      label: z.string().min(1).max(160),
      defaultValue: z.boolean().optional(),
      value: reactive(z.boolean().optional()),
    }),
    component: () => null,
  }),
  defineComponent({
    name: 'MotionConfirm',
    description: 'Original MotionLibrary Slide to Confirm. Supply a visible localized label and an explicit original action. Local Set/Reset uses the shared state; host effects follow the existing host permission and validation rules. The gesture checkmark acknowledges the user confirmation, not completion of a host effect. Use outside the original Form/Buttons slots, whose schema remains unchanged.',
    props: z.object({
      label: z.string().min(1).max(160),
      action: action(),
    }),
    component: () => null,
  }),
  defineComponent({
    name: 'MotionTabs',
    description: 'Original MotionLibrary Bouncy Tab Bar with 2..5 localized short titles and SF Symbols. Selects a zero-based local section index through the shared reactive owner; use the bound value in existing components. Supply an index within the items array; the default is zero. This is a selection control, not app navigation or an alternate Tabs content engine.',
    props: z.object({
      name: z.string().min(1).max(80),
      items: z.array(z.object({
        symbol: z.string().min(1).max(80),
        title: z.string().min(1).max(32),
      })).min(2).max(5),
      defaultValue: z.number().int().min(0).max(4).optional(),
      value: reactive(z.number().int().min(0).max(4).optional()),
    }),
    component: () => null,
  }),
  defineComponent({
    name: 'MotionScratch',
    description: 'Original MotionLibrary Scratch Card. Supply a visible localized reveal instruction and a text answer. The original scratch callback writes true to the shared Boolean field; stored or bound false wins over a default true. An admitted original Reset of that field also recreates only the ephemeral scratch cover, even while the Boolean is already false; unrelated fields and normal hydration keep their identities. A localized accessible reveal action uses the same callback and hides the answer from accessibility until revealed. This is a study presentation, not secret storage.',
    props: motionScratchProps,
    component: () => null,
  }),
  defineComponent({
    name: 'MotionPullCord',
    description: 'Original MotionLibrary Pull Cord Boolean control. Supply a visible localized label and localized on/off accessibility values. A tap, a threshold pull, or the original accessible action toggles the existing shared Boolean owner; a stored or bound false wins over a default true. Original Reset and hydration update that same value. The original cord owns only its temporary stretch/swing, which returns when the gesture ends. Disabled or streaming controls cannot receive pointer gestures or write their Boolean. Use for a local Boolean preference, not an implicit host or device command.',
    props: motionPullCordProps,
    component: () => null,
  }),
  defineComponent({
    name: 'MotionLoopGallery',
    description: 'Original MotionLibrary Looping Carousel for 1..10 real photos. Supply stable unique image IDs, real HTTPS sources or trusted host-owned preview sources, and localized alt text. Drag to browse cyclically and activate a loaded photo to use the existing full-size image inspector. Autoplay is disabled. Paging is local to the original component: it exposes no selected-index binding or implicit host action. The same ordered IDs retain local paging through hydration or caption/source updates; changing ordered membership recreates only the carousel. Original Set/Reset may update the image data through the existing shared owner. Local preview never acquires a model-supplied remote image.',
    props: motionLoopGalleryProps,
    component: () => null,
  }),
  defineComponent({
    name: 'MotionRange',
    description: 'Original MIT SpaceNation Sliders two-handle range control. Supply finite minimum < maximum, an ordered two-number defaultValue inside those bounds, localized visible/lower/upper labels, and an optional positive step (original default 0.001). Bind one [lower, upper] value through the existing reactive/form owner; stored zero and collapsed ranges are valid. Original drag and localized adjustable thumb actions share that same binding; crossing pushes the other endpoint as in the original default style. Original Set, Reset and hydration retain the shared value. Invalid order or out-of-bounds live data is not silently written back or clamped in the owner. Uses host RTL geometry, disabled hit testing and streaming guards. This is a local numeric range, with no implicit host effect or editing-completion action.',
    props: motionRangeProps,
    component: () => null,
  }),
  defineComponent({
    name: 'MotionVerticalSlider',
    description: 'Original MIT SpaceNation Sliders ValueSlider with its VerticalValueSliderStyle and DefaultThumb. Supply a localized visible label, finite minimum < maximum, a scalar defaultValue inside those bounds, and an optional positive step (original default 0.001). Bind one scalar through the existing reactive/form owner; stored zero remains zero. The original thumb drag increases upward in both locales. Localized adjustable actions take one bounded step through that same binding; original drag snapping and empty default style options stay upstream. Original Set, Reset and hydration retain the shared value. Invalid or out-of-bounds live data is unavailable without rewriting the owner. Disabled and streaming hit testing and callbacks are guarded. This is a local numeric preference, with no implicit host effect or editing-completion action.',
    props: motionVerticalSliderProps,
    component: () => null,
  }),
  defineComponent({
    name: 'MotionPoint',
    description: 'Original MIT SpaceNation Sliders PointSlider with RectangularPointSliderStyle and DefaultThumb. Supply one [x, y] defaultValue, finite increasing x/y bounds, a visible localized label, localized x/y axis labels and distinct localized increaseYLabel/decreaseYLabel actions. Optional positive xStep/yStep use the original 0.001 defaults. One existing reactive/form owner holds both independent coordinates; x may exceed y and zero is preserved. Original drag and public axis actions share bindings that merge into the latest pending pair. The real thumb is adjustable along x and exposes the supplied y actions. Only the original control mirrors horizontally in RTL; y increases upward. Set, Reset and hydration retain the same owner. Malformed or out-of-bounds live pairs become unavailable without normalization. Empty upstream style options, drag snapping, disabled/streaming gates and original source stay unchanged. No implicit host or editing-completion action.',
    props: motionPointProps,
    component: () => null,
  }),
  defineComponent({
    name: 'MotionReorder',
    description: 'Original MIT VisFitness ReorderableHStack on iOS and Mac Catalyst; native macOS is explicitly unavailable. Supply stable unique item IDs with localized text labels, a complete ordered-ID defaultValue, a visible group label and localized positionLabel/moveEarlierLabel/moveLaterLabel. The ordered-ID array belongs to the existing reactive/form owner. Original grip dragging and localized public accessibility moves use the same stable-ID mapping and original move convention; Set, Reset and hydration retain that owner. Empty and single-item collections are valid. Invalid live permutations are unavailable without normalization. Actual membership changes recreate only upstream transient drag state; reordering, labels and equal hydration do not. Original drag coordinates and horizontal layout remain physically left-to-right in every locale, while card text and accessibility labels use the host language; mirrored RTL drag is unsupported. Scroll manually outside the grip; automatic edge scrolling and cross-view drops are not enabled. Disabled/streaming gestures and writes are guarded. No implicit host effect or invented drag-completion action.',
    props: motionReorderProps,
    component: () => null,
  }),
  defineComponent({
    name: 'MotionHoldConfirm',
    description: 'Original MIT MotionLibrary Hold to Confirm with the original 1.2-second hold. Supply a visible localized label, a localized accessibility hint that explains immediate accessible activation, and an explicit original action. A completed hold invokes that action once; early release is repaired to reset the original fill target without invoking it. The original accessible action is intentionally immediate and does not play the hold checkmark/haptic. The existing native action owner handles local Set/Reset and host permission/validation; holding is not authorization or proof that a host effect succeeded. Disabled and streaming gestures/callbacks are guarded. The original ephemeral progress and animations remain in the component, with Reduce Motion honored; there is no second application state store. Physical cancellation/timing/visual acceptance remains separate from portable action tests. Use outside unchanged original Form/Buttons slots.',
    props: motionHoldConfirmProps,
    component: () => null,
  }),
  defineComponent({
    name: 'MotionReadingProgress',
    description: 'Original packaged MIT MotionLibrary ReadingProgressScrollView with its existing RTL bar anchoring. Supply a localized visible label and 1..16 plain-text paragraphs, each 1..800 UTF-16 code units; Markdown, HTML, URLs and code remain literal text. Optional viewport height is 120..480 points, default 240; the original 4-point bar is unchanged. Progress is derived from the actual native vertical scroll geometry, not a model-supplied percentage or application field. Existing Set/Reset and hydration may update paragraph data through the original owner. There is no read-completion action, link navigation, persistent reading position or new state store. Streaming/disabled content stays visible with native scrolling disabled. Native scroll interaction, progress pixels, large text, RTL and spoken accessibility remain separate acceptance obligations.',
    props: motionReadingProgressProps,
    component: () => null,
  }),
  defineComponent({
    name: 'MotionStackingCards',
    description: 'Original MIT MotionLibrary Stacking Cards as a scrollable live plain-text deck. Supply a localized visible label and 1..12 cards with unique stable IDs, localized titles and literal bodies. Bounds are UTF-16 code units: label/title 1..160, ID 1..80, body 1..1000. Optional viewport height is a finite 120..480 points, default 240. The exact original modifier pins, dims and scales cards that actually fit the native viewport; not-yet-measured or taller cards use ordinary scrolling so all text remains reachable at large Dynamic Type sizes. Text inherits host language, leading direction and theme; the original modifier honors Reduce Motion. Existing Set/Reset and hydration update card data and viewport through the shared owner, preserving exact stable IDs without normalization. There is no swipe, selection, completion action, field, Markdown/HTML rendering, link navigation or new application state store. Disabled/streaming cards remain readable with native scrolling disabled. Native scroll, card-update geometry, overlap pixels and spoken accessibility require separate acceptance.',
    props: motionStackingCardsProps,
    component: () => null,
  }),
];
