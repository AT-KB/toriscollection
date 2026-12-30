// node shot.js <一覧.json> [出力先]   一覧の depth はファイルのパス(庭の距離の絵)
const {chromium}=require('playwright');const fs=require('fs');const out=process.argv[3]||__dirname+'/out';
(async()=>{const b=await chromium.launch({args:['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--allow-file-access-from-files']});
const p=await b.newPage();p.on('console',m=>{if(!/ReadPixels|GPU stall/.test(m.text()))console.log('C',m.text().slice(0,1200))});p.on('pageerror',e=>console.log('E',e.message.slice(0,400)));
await p.goto('file://'+__dirname+'/index.html');await p.waitForFunction('window.ready',null,{timeout:60000});
for(const j of JSON.parse(fs.readFileSync(process.argv[2]))){if(j.depth)j.depth='file://'+j.depth;const d=await p.evaluate(o=>window.renderPlants(o),j);for(const k of['all','plant'])fs.writeFileSync(`${out}/${j.name}_${k}.png`,Buffer.from(d[k].split(',')[1],'base64'));fs.writeFileSync(`${out}/${j.name}_real.json`,JSON.stringify(d.info));console.log('ok',j.name,d.info.map(i=>i.kind+':'+i.n).join(' '));}
await b.close();})();
