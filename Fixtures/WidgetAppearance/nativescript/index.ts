import {Label, Page, StackLayout} from '@nativescript/core';
import {registerWindowFactory} from '@hanlin/window-factory';

registerWindowFactory(({id}) => {
  const page = new Page();
  page.actionBarHidden = true;
  const content = new StackLayout();
  content.padding = 24;
  const title = new Label();
  title.text = 'NativeScript appearance host';
  title.automationText = 'appearance-nativescript-host';
  title.textWrap = true;
  content.addChild(title);
  const owner = new Label();
  owner.text = 'Actual owner window: ' + id;
  owner.automationText = 'appearance-nativescript-owner';
  owner.textWrap = true;
  content.addChild(owner);
  page.content = content;
  return page;
});
