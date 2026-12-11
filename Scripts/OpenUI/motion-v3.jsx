import { defineComponent, reactive } from '@openuidev/react-lang';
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
];
