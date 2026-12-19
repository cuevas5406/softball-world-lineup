import assert from 'node:assert/strict';
import {bannerGeometry,carouselGeometry,profiles,campaignDestination,campaignClickDestination,carouselContent,campaignStatus,coverage} from './ad-preview.mjs';
assert.deepEqual(bannerGeometry(profiles.Celular), {width:360,height:72});
assert.deepEqual(bannerGeometry(profiles.Tablet), {width:800,height:160});
assert.deepEqual(bannerGeometry(profiles.Horizontal), {width:844,height:168.8});
assert.deepEqual(bannerGeometry(240), {width:240,height:52});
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

assert.equal(new URL(campaignClickDestination(whatsapp)).searchParams.get('text'),"¡Hola! Vi su publicidad en Softball World Lineup (SWL) y me gustaría conocer más sobre su oferta.");
const custom='https://api.whatsapp.com/send?phone=18294250699&text=Pedido&other=1';
const prepared=new URL(campaignClickDestination({contact_url:custom}));
assert.equal(prepared.searchParams.get('text'),'Pedido\nVi su publicidad en Softball World Lineup (SWL).');
assert.equal(prepared.searchParams.get('other'),'1');
assert.equal(campaignClickDestination({contact_url:prepared.toString()}),prepared.toString());
assert.equal(campaignClickDestination({website:'https://example.invalid'}),'https://example.invalid');
assert.equal(campaignClickDestination({phone:'18294250699'}),'tel:+18294250699');
