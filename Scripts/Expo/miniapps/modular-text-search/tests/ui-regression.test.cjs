const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const root=path.resolve(__dirname,'..'),read=p=>fs.readFileSync(path.join(root,p),'utf8'),hash=s=>crypto.createHash('sha256').update(s).digest('hex');
const app=read('App.tsx'),compat=read('src/ui/compat.tsx'),manifest=JSON.parse(read('script.json')),proof=JSON.parse(read('original-ui-source-proof.json'));
for(const [name,digests] of Object.entries(proof.files)){
 if(name==='originalApp')continue;
 const adapted=read(name);
 assert.equal(hash(adapted),digests.adaptedSHA256,name);
 let original=adapted;
 for(const [before,after,count] of (digests.accessibilityReplacements||[]).slice().reverse()){
  assert.equal(original.split(after).length-1,count,name+' accessibility-only adaptation count');
  original=original.split(after).join(before);
 }
 original=original.replace('from "../compat"','from "scripting"');
 for(const [before,after] of digests.typingReplacements||[])original=original.replace(after,before);
 assert.equal(hash(original),digests.originalSHA256,name+' must preserve original UI');
}
for(const token of ['<Searchable value={query} onValueChange={setQuery}','void search(submitted);','<IOSCard','<SearchOptionsPopover','<SearchResultCard','<EmptyState','<Toolbar.Content>','<Menu','onAppear={()=>{void loadMore()}}','hostServices.actions.register','expandedVersions','setQuery(item.label)'])assert.ok(app.includes(token),token);
for(const token of ['Popover.Trigger','Popover.Content','NativeButton','NativePicker','NativeTextField','M.buttonBorderShape','M.presentationDetents','PlatformColor'])assert.ok(compat.includes(token),token);
assert.ok(!app.includes('Check connection')&&!app.includes('Hanlin Native Searchable')&&!app.includes('NativeResultDetail'));
assert.ok(read('src/ui/components/SearchOptionsPopover.tsx').includes('["engine", "search", "sort", "filters", "text", "debug"]'));
assert.ok(read('src/engines/sefaria/client.js').includes('from "./nativeTransport.js"'));
assert.ok(read('src/engines/sefaria/nativeTransport.js').includes('NSURLSession.sharedSession.dataTaskWithRequestCompletionHandler('));
assert.equal(manifest.version,'1.5.1');assert.deepEqual(manifest.capabilities,['ios-native-api','network','inter-app.share']);
assert.deepEqual(manifest.entrypoints.map(x=>x.kind),['appIntent','share','translationUI','assistantTool']);
for(const [file,ids] of Object.entries({'App.tsx':['modular-search-result-summary','modular-filter','modular-language-menu'],'src/ui/components/SearchResultCard.tsx':['modular-result-reference-','modular-result-snippet-','modular-full-text-load-'],'src/ui/components/TextVersionView.tsx':['modular-loaded-version-','modular-full-text-body-','modular-version-language-'],'src/ui/components/ExpandedTextBlock.tsx':['modular-full-text-close-'],'src/ui/components/SearchOptionsPopover.tsx':['modular-filter-heading','modular-filter-done']}))for(const id of ids)assert.ok(read(file).includes(id),id);
console.log('PASS original UI source hashes, native control bindings, original search transport and all four entrypoints');
