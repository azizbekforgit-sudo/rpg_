import {chromium} from 'playwright';import fs from 'fs';
const b=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
const p=await b.newPage({viewport:{width:1600,height:900}});p.on('pageerror',e=>console.log(e.message));p.setDefaultTimeout(200000);
await p.goto('file:///home/claude/ez/g.html');await p.waitForFunction('window.ready');
const row=[['chinara',0,-19,0],['karagach',0,-9.5,0],['topol',0,0,0],['tut',0,8.5,0],['katalpa',0,16.5,0],['kust',0,21.5,2]];
if(process.argv[2]!='glb'){for(const m of [0,1]){console.log(JSON.stringify(await p.evaluate(([r,m])=>window.run(r,m,1600,900,[1,3,33,1,5.6,0,40]),[row,m])));await p.screenshot({path:`g${m}.png`})}
await p.evaluate(()=>window.run([['chinara',1,0,0]],0,1600,900,[5,1.7,9,0,5.5,0,55]));await p.screenshot({path:'close.png'})}
else for(const n of ['chinara','karagach','topol','tut','katalpa','kust'])for(let v=0;v<3;v++)for(const m of [0,1]){fs.writeFileSync(`out/${n}_${v}_${m?'mid':'near'}.glb`,Buffer.from(await p.evaluate(([n,v,m])=>window.glb(n,v,m),[n,v,m]),'base64'))}
if(process.argv[2]=='glb')console.log('ok');await b.close();
