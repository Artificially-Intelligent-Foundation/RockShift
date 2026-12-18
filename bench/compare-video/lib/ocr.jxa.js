// JXA: recognise text in a PNG with Vision; print JSON [{text, x, y, w, h}] in image pixels (top-left origin).
ObjC.import('Foundation'); ObjC.import('AppKit'); ObjC.import('Vision');
function run(argv) {
  const rep = $.NSBitmapImageRep.imageRepWithData($.NSData.dataWithContentsOfFile(argv[0]));
  const cg = rep.CGImage;
  const W = $.CGImageGetWidth(cg), H = $.CGImageGetHeight(cg);
  const req = $.VNRecognizeTextRequest.alloc.init;
  req.recognitionLevel = argv[1] === 'accurate' ? 0 : 1;
  req.usesLanguageCorrection = false;
  const h = $.VNImageRequestHandler.alloc.initWithCGImageOptions(cg, $.NSDictionary.dictionary);
  h.performRequestsError($.NSArray.arrayWithObject(req), null);
  const out = [], res = req.results;
  for (let i = 0; i < res.count; i++) {
    const o = res.objectAtIndex(i), c = o.topCandidates(1).objectAtIndex(0), b = o.boundingBox;
    out.push({ text: ObjC.unwrap(c.string), x: Math.round(b.origin.x * W), y: Math.round((1 - b.origin.y - b.size.height) * H), w: Math.round(b.size.width * W), h: Math.round(b.size.height * H) });
  }
  return JSON.stringify(out);
}
