const test=require("node:test");
const assert=require("node:assert/strict");
const {decode,direction,iou,announce,LABELS}=require("../web/assist.js");
const meta={width:640,height:360,scale:.5,padX:0,padY:70};
function mock(rows,transpose=false){
 const n=rows.length,data=new Float32Array(84*n);
 rows.forEach((r,i)=>{const [x,y,w,h,c,p]=r;for(const [j,v] of [[0,x],[1,y],[2,w],[3,h],[4+c,p]])data[transpose?i*84+j:j*n+i]=v;});
 return decode(data,transpose?[1,n,84]:[1,84,n],meta);
}
test("COCO label ordering",()=>{assert.equal(LABELS.length,80);assert.equal(LABELS[56],"chair");});
test("undo letterbox and normalize",()=>{const [d]=mock([[160,160,80,90,0,.9]]);assert.equal(d.label,"person");assert.deepEqual(d.box,[.375,.25,.625,.75]);assert.equal(d.direction,"ahead");});
test("NMS removes same-class duplicate but not other class",()=>{const d=mock([[160,160,80,90,0,.9],[160,160,80,90,0,.8],[160,160,80,90,56,.7]]);assert.equal(d.length,2);});
test("low confidence and outside image rejected",()=>assert.equal(mock([[100,100,20,20,0,.1],[20,10,10,10,0,.9]]).length,0));
test("transposed output supported",()=>assert.equal(mock([[40,160,20,20,56,.9]],true)[0].direction,"left"));
test("direction and speech do not claim distance",()=>{assert.equal(direction([.8,0,.9,1]),"right");assert.equal(announce({label:"chair",direction:"right"}),"chair detected on your right.");});
test("IoU identical and disjoint",()=>{assert.equal(iou([0,0,1,1],[0,0,1,1]),1);assert.equal(iou([0,0,.2,.2],[.3,.3,1,1]),0);});
test("unexpected shape fails closed",()=>assert.throws(()=>decode([], [1,6,10],meta)));
