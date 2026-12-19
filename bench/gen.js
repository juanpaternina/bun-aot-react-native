// Generates a synthetic bundle shaped like an RN app: many functions plus simulated render work.
const N = 4000;
let out = "var __t = [];\n";
for (let i = 0; i < N; i++) {
  out += `function f${i}(p){ var o={id:${i},k:"n${i}",v:p*${i % 97}+${i},c:[]}; if(p%3===0){o.c.push(p+${i});} return o; }\n`;
}
out += "function render(depth){ var r=[]; for(var i=0;i<depth;i++){ r.push(f0(i)); } return r; }\n";
out += "var acc=0; for (var j=0;j<" + 40000 + ";j++){ acc += (f" + 1 + "(j).v % 1000); }\n";
out += "var tree=render(20000); acc += tree.length;\n";
out += "var log = (typeof print === 'function') ? print : console.log; log('checksum ' + acc);\n";
require("fs").writeFileSync("bundle.js", out);
console.log("bytes", out.length);
