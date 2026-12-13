import assert from 'node:assert/strict';
import {bannerGeometry,carouselGeometry,profiles,campaignDestination,carouselContent} from './ad-preview.mjs';
assert.deepEqual(bannerGeometry(profiles.Celular), {width:344,height:60});
assert.deepEqual(bannerGeometry(profiles.Tablet), {width:784,height:84});
assert.deepEqual(bannerGeometry(profiles.Horizontal), {width:828,height:84});
assert.deepEqual(bannerGeometry(240), {width:224,height:60});
const whatsapp={whatsapp:'18294250699'};
assert.equal(campaignDestination(whatsapp),'https://wa.me/18294250699');
assert.equal(campaignDestination({...whatsapp,website:'https://example.invalid'}),'https://example.invalid');
assert.equal(carouselContent(whatsapp,{position:'2',category:'Torneo'}).position,2);
assert.throws(()=>carouselContent(whatsapp,{position:'-1',category:'Torneo'}));
assert.throws(()=>carouselContent({phone:'18294250699'},{position:'2',category:'Torneo'}));

assert.deepEqual(carouselGeometry(profiles.Celular),{width:328,height:120});
assert.deepEqual(carouselGeometry(profiles.Tablet),{width:768,height:120});
assert.deepEqual(carouselGeometry(profiles.Horizontal),{width:812,height:120});
