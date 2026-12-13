import {defineComponent, reactive} from '@openuidev/react-lang';
import {z} from 'zod';
const make=(name,description,props)=>defineComponent({name,description,props:z.object(props),component:()=>null});
const photo=z.object({id:z.string().min(1).max(80),src:z.string().url(),alt:z.string().max(160)});
export const motionV2Definitions=[
 make('MotionParallaxPhotos','Native original MotionLibrary parallax photo carousel. Supply real HTTPS photo sources or host-owned preview assets; drag to browse and tap a photo to inspect.',{items:z.array(photo).min(1).max(10),height:z.number().min(140).max(360).optional(),style:z.enum(["parallax","layered"]).optional()}),
 make('MotionProgressRing','Original MotionLibrary ring. Supply an actual measured fraction as 0..1; do not invent progress.',{value:z.number().min(0).max(1),label:z.string().max(120).optional()}),
 make('MotionStudyCard','Original MotionLibrary flip card for a real study question and answer. Tap to reveal. Uses local reactive value.',{name:z.string().min(1).max(80),front:z.string().min(1).max(500),back:z.string().min(1).max(1000),value:reactive(z.boolean().optional())})
];
