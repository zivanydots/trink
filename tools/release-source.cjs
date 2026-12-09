const fs=require('node:fs');
const path=require('node:path');
const assert=require('node:assert/strict');
const parser=require('./luaparse.cjs');

function stripLua(source){
  const original=parser.parse(source,{luaVersion:'5.1',comments:true,ranges:true});
  let result=source;
  // Whitespace inside a Lua long string is data, so retain it verbatim.
  // Only comment ranges are changed; don't trim other whitespace.
  for(const comment of original.comments.slice().reverse()){
    const [start,end]=comment.range;
    result=result.slice(0,start)+result.slice(start,end).replace(/[^\r\n]/g,' ')+result.slice(end);
  }
  const clean=parser.parse(result,{luaVersion:'5.1',comments:true});
  if(clean.comments.length)throw Error('Release Lua still contains comments');
  const before=parser.parse(source,{luaVersion:'5.1',comments:false});
  const after=parser.parse(result,{luaVersion:'5.1',comments:false});
  assert.deepStrictEqual(after,before,'Removing comments changed Lua syntax or string data');
  return result;
}

function releaseBytes(file){
  const source=fs.readFileSync(file);
  if(path.extname(file)==='.lua'&&path.basename(path.dirname(file))!=='Libs')return Buffer.from(stripLua(source.toString('utf8')),'utf8');
  if(path.extname(file)==='.xml')return Buffer.from(source.toString('utf8').replace(/<!--[\s\S]*?-->/g,''),'utf8');
  return source;
}
module.exports={stripLua,releaseBytes};
if(require.main===module)process.stdout.write(releaseBytes(process.argv[2]).toString('base64'));
