import { defineComponent, action, reactive } from '@openuidev/react-lang';
import { z } from 'zod';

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
];
