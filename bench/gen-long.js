// Steady-state load: the same kind of code, repeated until the JIT is warm.
let out = "var __t = [];\n";
for (let i = 0; i < 200; i++) {
  out += `function f${i}(p){ var o={id:${i},k:"n${i}",v:p*${i % 97}+${i},c:[]}; if(p%3===0){o.c.push(p+${i});} return o; }\n`;
}
out += `
function render(depth){ var r=[]; for(var i=0;i<depth;i++){ r.push(f0(i)); } return r; }
var acc = 0;
for (var round = 0; round < 1000; round++) {
  for (var j = 0; j < 20000; j++) { acc += (f1(j).v % 1000) + f2(j).c.length; }
  var tree = render(2000); acc += tree.length;
}
var log = (typeof print === 'function') ? print : console.log; log('checksum ' + acc);
`;
require("fs").writeFileSync("bundle-long.js", out);
