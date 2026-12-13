import assert from 'node:assert/strict';
import {bannerGeometry,carouselGeometry,profiles,campaignDestination,carouselContent,campaignStatus,coverage} from './ad-preview.mjs';
assert.deepEqual(bannerGeometry(profiles.Celular), {width:344,height:68.8});
assert.deepEqual(bannerGeometry(profiles.Tablet), {width:784,height:156.8});
assert.deepEqual(bannerGeometry(profiles.Horizontal), {width:828,height:165.6});
assert.deepEqual(bannerGeometry(240), {width:224,height:52});
const whatsapp={whatsapp:'18294250699'};
assert.equal(campaignDestination(whatsapp),'https://wa.me/18294250699');
assert.equal(campaignDestination({...whatsapp,website:'https://example.invalid'}),'https://example.invalid');
assert.equal(carouselContent(whatsapp,{position:'2',category:'Torneo'}).position,2);
assert.throws(()=>carouselContent(whatsapp,{position:'-1',category:'Torneo'}));
assert.throws(()=>carouselContent({phone:'18294250699'},{position:'2',category:'Torneo'}));

assert.deepEqual(carouselGeometry(profiles.Celular),{width:328,height:328/3});
assert.deepEqual(carouselGeometry(profiles.Tablet),{width:768,height:240});
assert.deepEqual(carouselGeometry(profiles.Horizontal),{width:812,height:240});

assert.equal(campaignStatus({enabled:true,starts_at:'2027-01-01',ends_at:'2027-02-01'},Date.parse('2026-12-13')), 'Programada');
assert.equal(campaignStatus({enabled:true,starts_at:'2026-01-01',ends_at:'2026-02-01'},Date.parse('2026-12-13')), 'Vencida');
assert.equal(campaignStatus({enabled:false}), 'Desactivada');
assert.deepEqual(coverage([]), []);
assert.deepEqual(coverage([{level:'sector',province:' Santo Domingo ',municipality:'Este',sector:'Alma Rosa'},
 {level:'radius',latitude:'18.5',longitude:'-69.9',km:'5'}]),[
 {level:'sector',province:'Santo Domingo',municipality:'Este',sector:'Alma Rosa'},
 {level:'radius',latitude:18.5,longitude:-69.9,km:5}]);
assert.throws(()=>coverage([{level:'radius',latitude:'',longitude:'0',km:'5'}]));
assert.throws(()=>coverage([{level:'municipality',province:'Duarte'}]));
