function appearanceCount() {
  const count = $storage.get('count') ?? 0;
  if (!Number.isSafeInteger(count) || count < 0 || count >= Number.MAX_SAFE_INTEGER) {
    throw Error('Appearance count is not a supported integer');
  }
  return count;
}

function addAppearance() {
  if (!$storage.set('count', appearanceCount() + 1)) {
    throw Error('Appearance count was not committed');
  }
}

const count = appearanceCount();
$render(<vstack spacing="3" background="clear">
  <hstack spacing="8">
    <text font="caption">ScriptWidget</text>
    <text font="caption">{'Appearance count: ' + count}</text>
  </hstack>
  <hstack spacing="8">
    <vstack alignment="leading" spacing="2" frame="80,max,leading">
      <text font="caption" color="primary">Primary</text>
      <text font="caption" color="secondary">Secondary</text>
      <text font="caption" color="white" padding="2" background="#19324D">Local patch</text>
      <button actionID="increment"><text font="caption">Add</text></button>
    </vstack>
    <hstack spacing="3">
      <vstack spacing="2" frame="32,max">
        <image name="assets/appearance-reference.png" frame="32,24" mode="fit" accentedRenderingMode="accented"/>
        <text font="caption">A</text>
      </vstack>
      <vstack spacing="2" frame="32,max">
        <image name="assets/appearance-reference.png" frame="32,24" mode="fit" accentedRenderingMode="desaturated"/>
        <text font="caption">D</text>
      </vstack>
      <vstack spacing="2" frame="32,max">
        <image name="assets/appearance-reference.png" frame="32,24" mode="fit" accentedRenderingMode="accentedDesaturated"/>
        <text font="caption">AD</text>
      </vstack>
      <vstack spacing="2" frame="32,max">
        <image name="assets/appearance-reference.png" frame="32,24" mode="fit" accentedRenderingMode="fullColor"/>
        <text font="caption">FC</text>
      </vstack>
    </hstack>
  </hstack>
</vstack>);
