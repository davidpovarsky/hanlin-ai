import { defineComponent, action, reactive } from '@openuidev/react-lang';
import { z } from 'zod';

const n = z.number().min(-1e12).max(1e12);
const fraction = z.number().min(0).max(1);
const label = z.string().max(160);
const values = z.array(n).min(2).max(64);
const make = (name, description, props) => defineComponent({
  name, description, props: z.object(props),
  // These definitions are used ONLY by the original SwiftUI evaluator.
  // No React imitation, no fake executable web component.
  component: () => null,
});

export const motionDefinitions = [
  make('MotionNumber', 'Original MotionLibrary rolling numeric metric. Supply the real number; no simulated timer.',
    {value:n, label:label.optional(), fractionDigits:z.number().int().min(0).max(4).optional()}),
  make('MotionGauge', 'Original spring needle gauge; normalized value 0..1. Label may express the actual units.',
    {value:fraction, label:label.optional()}),
  make('MotionTicker', 'Original animated price or signed metric; highlights real value changes.',
    {value:n, prefix:z.string().max(12).optional(), fractionDigits:z.number().int().min(0).max(4).optional()}),
  make('MotionBars', 'Original growing bar visualization, for 2..64 nonnegative values. Use ordinary labeled charts for precise axis comparisons.',
    {values:z.array(z.number().min(0).max(1e12)).min(2).max(64), label:label.optional()}),
  make('MotionLine', 'Original drawing line visualization, for 2..64 numeric data points.',
    {values, label:label.optional()}),
  make('MotionRating', 'Original interactive star rating. Use a bound value, or a default; edits enter the original form state.',
    {name:z.string().min(1).max(80), maximum:z.number().int().min(1).max(7), defaultValue:z.number().int().min(0).max(7).optional(), value:reactive(z.number().int().min(0).max(7).optional())}),
  make('MotionCheck', 'Original animated checkmark. True only for actual completion or a user-operated local selection.',
    {checked:z.boolean(), label:label.optional()}),
  make('MotionBoard', 'Original split-flap text board. Short label, up to 12 characters.',
    {text:z.string().max(12)}),
  make('MotionMorphText', 'Original manually selected morphing text; no uncontrolled looping. Select one of up to five short strings.',
    {words:z.array(z.string().max(36)).min(1).max(5), selectedIndex:z.number().int().min(0).max(4)}),
  make('MotionDownload', 'Original download/progress button. Null progress means ready; use actual host-supplied progress or explicit local preview state. Use only admitted actions.',
    {label:z.string().max(30), progress:fraction.nullable(), action:action().optional()}),
  make('MotionFan', 'Original fanning stack of 1..5 summary cards. Titles and values are supplied data; the spread flag is controlled by a binding.',
    {items:z.array(z.object({title:z.string().max(50),value:z.string().max(30)})).min(1).max(5), spread:z.boolean()}),
];
export const motionNames = motionDefinitions.map(d => d.name);
