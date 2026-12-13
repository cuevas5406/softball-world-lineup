export const profiles={Celular:360,Tablet:800,Horizontal:844};
export function bannerGeometry(width){
 return {width:Math.max(0,width-16),height:Math.max(60,Math.min(84,width/6))};
}
export function carouselGeometry(width){
 return {width:Math.max(0,width-32),height:120};
}
export function campaignDestination(row){
 return row.contact_url||row.website||(row.whatsapp?'https://wa.me/'+row.whatsapp:
  row.phone?'tel:+'+row.phone:'');
}
export function carouselContent(row,fields){
 const destination=campaignDestination(row);
 const position=Number(fields.position);
 if(!/^https:\/\//i.test(destination)||!Number.isInteger(position)||position<0||position>9999||
    !['Promoción','Novedad','Torneo','Comunicado'].includes(fields.category)) throw Error('Publicación inválida');
 return {...row,destination,position,category:fields.category};
}
