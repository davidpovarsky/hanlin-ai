import React, { useEffect, useMemo, useRef, useState } from 'react';
import { View, PlatformColor } from 'react-native';
import { Host, NavigationStack, Searchable, List, Section, Toolbar, ToolbarItem, hostServices } from '@hanlin/expo-ui';
import { navigationTitle, navigationBarTitleDisplayMode, listStyle } from '@hanlin/expo-ui/modifiers';
import { Button, HStack, Label, Menu, ProgressView, Text, VStack } from './src/ui/compat';
import { getSearchEngine, listSearchEngines, cloneDefaultSearchOptions, cloneDefaultTextOptions } from './src/engines/registry';
import { appendUniqueResults, groupSearchResults } from './src/logic/searchGrouping';
import { tFactory, getQuickQueries, formatNumber, isRtlLocale, getInitialLocale } from './src/logic/localization';
import { splitLooseList } from './src/logic/textUtils';
import { normalizeEntrypointInput } from './src/logic/entrypointInput';
import { EmptyState } from './src/ui/components/EmptyState';
import { IOSCard } from './src/ui/components/IOSCard';
import { SearchOptionsPopover } from './src/ui/components/SearchOptionsPopover';
import { SearchResultCard } from './src/ui/components/SearchResultCard';
type SearchOptions = Record<string, any>;
type TextOptions = Record<string, any>;
type TextLoaderState = { loading: boolean; error: string; data: any | null };

export default function App() {
  const [locale,setLocale] = useState(()=>getInitialLocale(Intl.DateTimeFormat().resolvedOptions().locale || 'he'));
  const t = useMemo(() => tFactory(locale),[locale]);
  const [engineId,setEngineId] = useState('sefaria');
  const engine = useMemo(() => getSearchEngine(engineId),[engineId]);
  const engines = useMemo(() => listSearchEngines(),[]);
  const [query,setQuery] = useState('');
  const [submittedQuery,setSubmittedQuery] = useState('');
  const [searchOptions,setSearchOptions] = useState<SearchOptions>(()=>cloneDefaultSearchOptions('sefaria'));
  const [textOptions,setTextOptions] = useState<TextOptions>(()=>cloneDefaultTextOptions('sefaria'));
  const [filtersText,setFiltersText] = useState('');
  const [filterFieldsText,setFilterFieldsText] = useState('');
  const [aggsText,setAggsText] = useState('path');
  const [customVersionsText,setCustomVersionsText] = useState('');
  const [showOptions,setShowOptions] = useState(false);
  const [showPayload,setShowPayload] = useState(false);
  const [isLoading,setIsLoading] = useState(false);
  const [isLoadingMore,setIsLoadingMore] = useState(false);
  const [hasMore,setHasMore] = useState(false);
  const [error,setError] = useState('');
  const [meta,setMeta] = useState<any>(null);
  const [lastSearchOptions,setLastSearchOptions] = useState<SearchOptions|null>(null);
  const [results,setResults] = useState<any[]>([]);
  const [expanded,setExpanded] = useState<Record<string,TextLoaderState>>({});
  const [expandedVersions,setExpandedVersions] = useState<Record<string,boolean>>({});
  const searching = useRef(false);
  const loadingPage = useRef(false);
  const actionSearch = useRef<(parameters: unknown) => Promise<{ query: string; total: number } | null>>(async () => null);
  useEffect(() => {
    let mounted = true;
    void hostServices.actions.register({ search: ({ parameters }) => actionSearch.current(parameters) })
      .catch(error => { if (mounted) setError(String(error?.message ?? error)); });
    return () => { mounted = false; };
  }, []);

  const groups = useMemo(() => groupSearchResults(results),[results]);
  const suggestions = useMemo(() => getQuickQueries(locale).map(item=>({id:item,label:item})),[locale]);
  const effective = (q:string,start=0,size=searchOptions.size) => ({
    ...searchOptions, query:q, start, size,
    filters:splitLooseList(filtersText),
    filter_fields:splitLooseList(filterFieldsText),
    aggs:splitLooseList(aggsText)
  });

  const payload = useMemo(() => {
    try {
      return JSON.stringify(engine.buildSearchPayload(effective(query)), null, 2);
    } catch {
      return '';
    }
  },[engineId,query,searchOptions,filtersText,filterFieldsText,aggsText]);

  async function search(value?:string, invoked = false): Promise<{ query: string; total: number } | null> {
    if (searching.current) {
      if (invoked) throw new Error('A search is already running.');
      return null;
    }
    const q = String(value ?? query).trim();
    if(!q){
      setError(t('noQueryError'));
      setMeta(null);
      setResults([]);
      setSubmittedQuery('');
      setHasMore(false);
      if (invoked) throw new Error(t('noQueryError'));
      return null;
    }
    searching.current = true;
    const options = effective(q,0);
    setIsLoading(true);
    setError('');
    setExpanded({});
    setExpandedVersions({});
    setHasMore(false);
    try {
      const response = await engine.search(options);
      const incoming = Array.isArray(response?.results) ? response.results : [];
      const total = typeof response.total === 'object'
        ? Number(response.total.value||0)
        : Number(response.total||0);
      setResults(incoming);
      setMeta({...response,total});
      setSubmittedQuery(q);
      setLastSearchOptions(options);
      setHasMore(incoming.length>0 && incoming.length<total);
      if(incoming.length===0)setError(t('noResultsError'));
      return { query: q, total };
    } catch(e:any) {
      setError(e?.message || String(e));
      setResults([]);
      setMeta(null);
      setSubmittedQuery('');
      setHasMore(false);
      if (invoked) throw e;
      return null;
    } finally {
      searching.current = false;
      setIsLoading(false);
    }
  }

  actionSearch.current = async parameters => {
    const input = normalizeEntrypointInput(parameters);
    if (input.locale) setLocale(input.locale);
    setQuery(input.query);
    return search(input.query, true);
  };

  async function loadMore() {
    if(searching.current||loadingPage.current||isLoading||isLoadingMore||
       !hasMore||!submittedQuery)return;
    loadingPage.current = true;
    setIsLoadingMore(true);
    setError('');
    const base = lastSearchOptions || effective(submittedQuery);
    const options = {...base,query:submittedQuery,start:results.length,
      size:Math.max(1,Math.min(100,Number(base.size||20)))};
    try {
      const response = await engine.search(options);
      const merged = appendUniqueResults(results,response.results||[]);
      const total = typeof response.total === 'object'
        ? Number(response.total.value||0) : Number(response.total||0);
      setResults(merged.results);
      setMeta((current:any) => current
        ? {...current,took:response.took,total,aggregations:response.aggregations}
        : response);
      setHasMore(merged.added.length>0 && merged.results.length<total);
    } catch(e:any) {
      setError(e?.message||String(e));
    } finally {
      loadingPage.current = false;
      setIsLoadingMore(false);
    }
  }

  async function loadFullText(entry:any) {
    if(!entry?.ref)return;
    const id = String(entry.id);
    setExpanded(old=>({...old,[id]:{loading:true,error:'',data:null}}));
    try {
      const data = await engine.getText(entry.ref,{
        ...textOptions,customVersions:customVersionsText
      });
      setExpanded(old=>({...old,[id]:{loading:false,error:'',data}}));
    } catch(e:any) {
      setExpanded(old=>({...old,[id]:{loading:false,error:e?.message||String(e),data:null}}));
    }
  }

  function resetOptions() {
    setSearchOptions(cloneDefaultSearchOptions(engine.id));
    setTextOptions(cloneDefaultTextOptions(engine.id));
    setFiltersText('');
    setFilterFieldsText('');
    setAggsText('path');
    setCustomVersionsText('');
    setShowPayload(false);
  }

  function switchEngine(next:string) {
    const nextEngine = getSearchEngine(next);
    setEngineId(nextEngine.id);
    setSearchOptions(cloneDefaultSearchOptions(nextEngine.id));
    setTextOptions(cloneDefaultTextOptions(nextEngine.id));
    setFiltersText('');
    setFilterFieldsText('');
    setAggsText((nextEngine.defaultSearchOptions?.aggs||['path']).join(', '));
    setCustomVersionsText('');
    setShowPayload(false);
    setLastSearchOptions(null);
    setResults([]);
    setExpanded({});
    setExpandedVersions({});
    setMeta(null);
    setSubmittedQuery('');
    setHasMore(false);
    setError('');
  }

  const rtl=isRtlLocale(locale);
  const activeFilters=useMemo(()=>[
    ...splitLooseList(filtersText),
    ...(searchOptions.type==='sheet'?splitLooseList(filterFieldsText):[])
  ],[filtersText,filterFieldsText,searchOptions.type]);
  const filterButtonTitle=activeFilters.length
    ?t('filtersButtonWithCount',{count:formatNumber(activeFilters.length,locale)}):t('filtersButton');
  const summaryTitle=meta?t('searchResultsFor',{query:submittedQuery}):t('quickExamples');
  const totalText=meta?t('totalResults',{total:formatNumber(meta.total,locale)}):t('emptyMessage');
  function closeExpanded(id:string) {
    setExpanded(current=>{const copy={...current};delete copy[id];return copy;});
  }
  function toggleVersions(id:string) {
    setExpandedVersions(current=>({...current,[id]:!current[id]}));
  }

  return <View style={{flex:1,backgroundColor:PlatformColor('systemGroupedBackgroundColor')}}>
    <Host key={locale} style={{flex:1}} layoutDirection={rtl?'rightToLeft':'leftToRight'}>
      <NavigationStack modifiers={[navigationTitle(t('appTitle')),navigationBarTitleDisplayMode('large')]}>
        <Toolbar>
          <Searchable value={query} onValueChange={setQuery}
            onSubmit={(submitted)=>{setQuery(submitted);void search(submitted);}}
            prompt={t('searchPrompt')}
            suggestions={<>{suggestions.map(item=><Button key={item.id} title={item.label} action={()=>setQuery(item.label)}/>)}</>}>
            <List modifiers={[listStyle('insetGrouped')]}>
        <Section>
          <IOSCard spacing={12} background="systemBackground">
            <HStack spacing={10} frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}>
              <VStack spacing={3} alignment={rtl ? "trailing" : "leading"} frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}>
                <Text accessibilityIdentifier="modular-search-summary" font="headline" fontWeight="semibold">{summaryTitle}</Text>
                <Text font="subheadline" foregroundStyle="secondaryLabel" multilineTextAlignment={rtl ? "trailing" : "leading"}>
                  {totalText}
                </Text>
              </VStack>
            </HStack>

            {!meta ? (
              <HStack spacing={6} frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}>
                {suggestions.slice(0, 3).map(item => (
                  <Button
                    key={item.id}
                    title={item.label}
                    action={() => setQuery(item.label)}
                    buttonStyle="bordered"
                    buttonBorderShape="capsule"
                    controlSize="small"
                  />
                ))}
              </HStack>
            ) : null}

            <HStack spacing={8} frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}>
              <Button
                title={isLoading ? t("searching") : t("searchNow")}
                systemImage="magnifyingglass"
                action={() => void search(query)}
                disabled={isLoading || isLoadingMore}
                buttonStyle="borderedProminent"
                buttonBorderShape="capsule"
                controlSize="small"
              />
              <Button
                title={filterButtonTitle}
                accessibilityIdentifier="modular-filter"
                systemImage="line.3.horizontal.decrease.circle"
                action={() => setShowOptions(true)}
                buttonStyle="bordered"
                buttonBorderShape="capsule"
                controlSize="small"
                popover={{
                  isPresented: showOptions,
                  onChanged: setShowOptions,
                  presentationCompactAdaptation: "popover",
                  arrowEdge: "top",
                  content: <SearchOptionsPopover
                    locale={locale}
                    engine={engine}
                    engineId={engineId}
                    engines={engines}
                    onEngineChanged={switchEngine}
                    t={t}
                    searchOptions={searchOptions}
                    setSearchOptions={setSearchOptions}
                    textOptions={textOptions}
                    setTextOptions={setTextOptions}
                    filtersText={filtersText}
                    setFiltersText={setFiltersText}
                    filterFieldsText={filterFieldsText}
                    setFilterFieldsText={setFilterFieldsText}
                    aggsText={aggsText}
                    setAggsText={setAggsText}
                    customVersionsText={customVersionsText}
                    setCustomVersionsText={setCustomVersionsText}
                    showPayload={showPayload}
                    setShowPayload={setShowPayload}
                    activeFilters={activeFilters}
                    onReset={resetOptions}
                    onClose={() => setShowOptions(false)}
                  />
                }}
              />
            </HStack>
          </IOSCard>
        </Section>

        {showPayload ? (
          <Section header={<Text textCase={null}>{t("payload")}</Text>}>
            <Text font="caption" monospaced>{payload}</Text>
          </Section>
        ) : null}

        {isLoading ? (
          <Section>
            <HStack spacing={10}>
              <ProgressView />
              <Text>{t("searchingSource", { source: engine.sourceLabel || engine.label })}</Text>
            </HStack>
          </Section>
        ) : null}

        {error ? (
          <Section>
            <IOSCard background="tertiarySystemGroupedBackground">
              <Label title={t("message")} systemImage="info.circle" foregroundStyle={results.length ? "systemOrange" : "systemRed"} />
              <Text font="footnote" foregroundStyle="secondaryLabel">{error}</Text>
            </IOSCard>
          </Section>
        ) : null}

        {meta ? (
          <Section header={<Text accessibilityIdentifier="modular-search-result-summary" textCase={null}>{t("resultSummary")}</Text>}>
            <HStack spacing={8}>
              <Label title={t("shownResults", { count: formatNumber(groups.length, locale) })} systemImage="list.bullet" />
              <Text foregroundStyle="secondaryLabel">{t("fromTotal", { total: formatNumber(meta.total, locale) })}</Text>
              {meta.took != null ? <Text foregroundStyle="secondaryLabel">· {meta.took}ms</Text> : null}
            </HStack>
          </Section>
        ) : null}

        {groups.length ? (
          <Section header={<Text textCase={null}>{t("resultsTitle")}</Text>}>
            {groups.map((group: any, index: number) => (
              <SearchResultCard
                key={group.id}
                locale={locale}
                t={t}
                group={group}
                expandedStates={expanded}
                versionsExpanded={Boolean(expandedVersions[group.id])}
                onToggleVersions={() => toggleVersions(group.id)}
                onLoadFullText={loadFullText}
                onClose={closeExpanded}
                engine={engine}
              />
            ))}

            {hasMore ? (
              <HStack
                spacing={10}
                frame={{ maxWidth: "infinity", alignment: "center" }}
                padding={12}
                onAppear={()=>{void loadMore()}}
              >
                {isLoadingMore ? <ProgressView /> : null}
                <Text font="footnote" foregroundStyle="secondaryLabel">
                  {isLoadingMore ? t("loadingMore") : t("loadingMoreHint")}
                </Text>
              </HStack>
            ) : meta && results.length ? (
              <Text font="footnote" foregroundStyle="secondaryLabel" frame={{ maxWidth: "infinity", alignment: "center" }}>
                {t("endOfResults")}
              </Text>
            ) : null}
          </Section>
        ) : !isLoading && !error ? (
          <Section>
            <EmptyState
              title={t("emptyTitle")}
              message={t("emptyMessage")}
            />
          </Section>
        ) : null}
            </List>
          </Searchable>
          <Toolbar.Content>
            <ToolbarItem placement="topBarTrailing">
              <Menu accessibilityIdentifier="modular-language-menu" title={locale==='he'?t('hebrew'):t('english')} systemImage="globe">
                <Button title={t('hebrew')} action={()=>setLocale('he')}/>
                <Button accessibilityIdentifier="modular-language-en" title={t('english')} action={()=>setLocale('en')}/>
              </Menu>
            </ToolbarItem>
            <ToolbarItem placement="topBarTrailing">
              <Button title={t('search')} systemImage="magnifyingglass" action={()=>{void search(query)}} disabled={isLoading||isLoadingMore}/>
            </ToolbarItem>
          </Toolbar.Content>
        </Toolbar>
      </NavigationStack>
    </Host>
  </View>;
}
