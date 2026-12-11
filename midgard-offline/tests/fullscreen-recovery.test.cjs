'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const path = require('node:path');
const script = fs.readFileSync(path.join(__dirname,'../cloudflare/fullscreen-toggle.js'),'utf8');

function boot(touch) {
  const events={}, winEvents={}, elements={};
  const doc = {
    readyState:'complete', fullscreenElement:null,
    createElement(){return {style:{}, hidden:false, setAttribute(){}, addEventListener(k,v){this[k]=v;}};},
    getElementById(id){return elements[id];},
    addEventListener(k,v){events[k]=v;},
    body:{appendChild(el){elements[el.id]=el;}},
    documentElement:{requestFullscreen(){doc.fullscreenElement=doc.documentElement; events.fullscreenchange();return Promise.resolve();}},
    exitFullscreen(){doc.fullscreenElement=null;events.fullscreenchange();return Promise.resolve();}
  };
  const win = {navigator: {userAgent: touch ? 'Android Mobile' : 'Windows NT', platform: touch ? 'Linux' : 'Win32'}, matchMedia:()=>({matches:touch}),innerHeight:390,innerWidth:844,addEventListener(k,v){winEvents[k]=v;}};
  vm.runInNewContext(script,{window:win,document:doc,screen:{orientation:{addEventListener(){}}},console});
  return {doc,win,events,winEvents,button:elements['svv-fullscreen']};
}
test('mobile restores fullscreen action in running HUD after interruption',async()=>{
  const b=boot(true);
  assert.equal(b.button.hidden,false);
  b.win._svvSetFullscreenMenu(false);
  assert.equal(b.button.hidden,true,'no overlay before first fullscreen');
  b.win._svvSetFullscreenMenu(true);
  await b.button.click({preventDefault(){},stopPropagation(){}});
  b.win._svvSetFullscreenMenu(false);
  assert.equal(b.button.hidden,true);
  b.doc.fullscreenElement=null;
  b.events.fullscreenchange();
  b.events.visibilitychange();
  b.winEvents.pageshow();
  b.winEvents.focus();
  assert.equal(b.button.hidden,false);
  assert.equal(b.button.style.left,'50%');
  await b.button.click({preventDefault(){},stopPropagation(){}});
  assert.equal(b.button.hidden,true);
});
test('desktop retains no floating combat overlay',()=>{
  const b=boot(false);
  b.win._svvSetFullscreenMenu(false);
  b.winEvents.focus();
  assert.equal(b.button.hidden,true);
  b.win._svvSetFullscreenMenu(true);
  assert.equal(b.button.hidden,false);
  assert.equal(b.button.style.right,'12px');
});
