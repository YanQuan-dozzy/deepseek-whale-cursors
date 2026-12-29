// SPDX-License-Identifier: GPL-3.0-only
'use strict';

// Windows CUR: bottom-up BGRA pixels, followed by the 1-bit AND mask.
const u16=n=>{let b=Buffer.alloc(2);b.writeUInt16LE(n);return b};
const u32=n=>{let b=Buffer.alloc(4);b.writeUInt32LE(n);return b};
const join=(...parts)=>Buffer.concat(parts.map(p=>typeof p==='string'?Buffer.from(p,'ascii'):p));
const xy=(v,n)=>Math.floor(v*n/64);
function bitmap(size,rgba){
  if (!Number.isInteger(size) || size < 1 || size > 255 || rgba.length !== size*size*4)
    throw new RangeError('Invalid dimensions or RGBA buffer');
  const stride=Math.ceil(size/32)*4;
  const dib=Buffer.alloc(size*size*4),mask=Buffer.alloc(size*stride);
  for(let y=0;y<size;y++)for(let x=0;x<size;x++){
    const i=4*(y*size+x),d=4*((size-y-1)*size+x),a=rgba[i+3];
    if(a<=4){mask[(size-y-1)*stride+(x>>3)]|=128>>(x%8);continue;}
    dib[d]=rgba[i+2];dib[d+1]=rgba[i+1];dib[d+2]=rgba[i];dib[d+3]=a;
  }
  return join(u32(40),u32(size),u32(size*2),u16(1),u16(32),u32(0),u32(dib.length),Buffer.alloc(16),dib,mask);
}
function cursor(role,bitmaps){
  const head=[u16(0),u16(2),u16(bitmaps.length)];
  let offset=6+bitmaps.length*16;
  for(const {size:n,buf:b} of bitmaps){
    head.push(Buffer.from([n,n,0,0]),u16(xy(role.x,n)),u16(xy(role.y,n)),u32(b.length),u32(offset));
    offset+=b.length;
  }
  return join(...head,...bitmaps.map(i=>i.buf));
}
function chunk(key,data){return join(key,u32(data.length),data,Buffer.alloc(data.length%2))}
function ani(frames,rates){
  const n=frames.length;
  if (!n || n !== rates.length || !rates.every(v => Number.isInteger(v) && v>0 && v<=0xffffffff))
    throw new RangeError('Each frame must have a positive duration');
  const hdr=join(...[36,n,n,0,0,32,1,rates[0],1].map(u32));
  return chunk('RIFF',join('ACON',chunk('anih',hdr),chunk('rate',join(...rates.map(u32))),
              chunk('LIST',join('fram',...frames.map(f=>chunk('icon',f))))));
}

module.exports = {bitmap,cursor,ani};
