import {test} from 'node:test';
import assert from 'node:assert/strict';
import {openuiLibrary} from './.catalogs.generated.mjs';
import {NativeRuntime} from './native-runtime.mjs';
test('retirement receipt is only for complete valid inert upstream projection', () => {
  let status,tree;
  const r = new NativeRuntime({library:openuiLibrary,policy:'localPreview',onTree:(t,s)=>{tree=t;status=s},onState:()=>{},onAction:()=>{},onError:()=>{}});
  r.update('root = Stack([TextContent("Static")])',false,{});
  assert.equal(status.readOnly,false);
  r.update('root = Stack([TextContent("Static")])',true,{});
  assert.equal(status.complete,true);assert.equal(status.valid,true);assert.equal(status.readOnly,true);
  assert.equal(tree.typeName,'Stack');
  r.update('$v = "sample"\nroot = Stack([TextContent($v)])',true,{});
  assert.equal(status.readOnly,false);
  r.update('root = Stack([Button("Continue",@ToAssistant("Continue"))])',true,{});
  assert.equal(status.readOnly,false);
  r.dispose();
});
