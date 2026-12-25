BEGIN;
SET LOCAL lock_timeout = '5s';

CREATE TABLE swl_private.v59_team_municipalities (
  province text NOT NULL,
  municipality text NOT NULL,
  PRIMARY KEY (province, municipality)
);
REVOKE ALL ON TABLE swl_private.v59_team_municipalities FROM PUBLIC, anon, authenticated, service_role;

INSERT INTO swl_private.v59_team_municipalities (province, municipality) VALUES
  ('Distrito Nacional', 'Distrito Nacional'),
  ('Azua', 'Azua de Compostela'),
  ('Azua', 'Estebanía'),
  ('Azua', 'Guayabal'),
  ('Azua', 'Las Charcas'),
  ('Azua', 'Las Yayas de Viajama'),
  ('Azua', 'Padre Las Casas'),
  ('Azua', 'Peralta'),
  ('Azua', 'Pueblo Viejo'),
  ('Azua', 'Sabana Yegua'),
  ('Azua', 'Tábara Arriba'),
  ('Baoruco', 'Neiba'),
  ('Baoruco', 'Galván'),
  ('Baoruco', 'Los Ríos'),
  ('Baoruco', 'Tamayo'),
  ('Baoruco', 'Villa Jaragua'),
  ('Barahona', 'Barahona'),
  ('Barahona', 'Cabral'),
  ('Barahona', 'El Peñón'),
  ('Barahona', 'Enriquillo'),
  ('Barahona', 'Fundación'),
  ('Barahona', 'Jaquimeyes'),
  ('Barahona', 'La Ciénaga'),
  ('Barahona', 'Las Salinas'),
  ('Barahona', 'Paraíso'),
  ('Barahona', 'Polo'),
  ('Barahona', 'Vicente Noble'),
  ('Dajabón', 'Dajabón'),
  ('Dajabón', 'El Pino'),
  ('Dajabón', 'Loma de Cabrera'),
  ('Dajabón', 'Partido'),
  ('Dajabón', 'Restauración'),
  ('Duarte', 'San Francisco de Macorís'),
  ('Duarte', 'Arenoso'),
  ('Duarte', 'Castillo'),
  ('Duarte', 'Eugenio María de Hostos'),
  ('Duarte', 'Las Guáranas'),
  ('Duarte', 'Pimentel'),
  ('Duarte', 'Villa Riva'),
  ('El Seibo', 'El Seibo'),
  ('El Seibo', 'Miches'),
  ('Elías Piña', 'Comendador'),
  ('Elías Piña', 'Bánica'),
  ('Elías Piña', 'El Llano'),
  ('Elías Piña', 'Hondo Valle'),
  ('Elías Piña', 'Juan Santiago'),
  ('Elías Piña', 'Pedro Santana'),
  ('Espaillat', 'Moca'),
  ('Espaillat', 'Cayetano Germosén'),
  ('Espaillat', 'Gaspar Hernández'),
  ('Espaillat', 'Jamao al Norte'),
  ('Hato Mayor', 'Hato Mayor del Rey'),
  ('Hato Mayor', 'El Valle'),
  ('Hato Mayor', 'Sabana de la Mar'),
  ('Hermanas Mirabal', 'Salcedo'),
  ('Hermanas Mirabal', 'Tenares'),
  ('Hermanas Mirabal', 'Villa Tapia'),
  ('Independencia', 'Jimaní'),
  ('Independencia', 'Cristóbal'),
  ('Independencia', 'Duvergé'),
  ('Independencia', 'La Descubierta'),
  ('Independencia', 'Mella'),
  ('Independencia', 'Postrer Río'),
  ('La Altagracia', 'Higüey'),
  ('La Altagracia', 'San Rafael del Yuma'),
  ('La Romana', 'La Romana'),
  ('La Romana', 'Guaymate'),
  ('La Romana', 'Villa Hermosa'),
  ('La Vega', 'La Concepción de La Vega'),
  ('La Vega', 'Constanza'),
  ('La Vega', 'Jarabacoa'),
  ('La Vega', 'Jima Abajo'),
  ('María Trinidad Sánchez', 'Nagua'),
  ('María Trinidad Sánchez', 'Cabrera'),
  ('María Trinidad Sánchez', 'El Factor'),
  ('María Trinidad Sánchez', 'Río San Juan'),
  ('Monseñor Nouel', 'Bonao'),
  ('Monseñor Nouel', 'Maimón'),
  ('Monseñor Nouel', 'Piedra Blanca'),
  ('Monte Cristi', 'Montecristi'),
  ('Monte Cristi', 'Castañuela'),
  ('Monte Cristi', 'Guayubín'),
  ('Monte Cristi', 'Las Matas de Santa Cruz'),
  ('Monte Cristi', 'Pepillo Salcedo'),
  ('Monte Cristi', 'Villa Vásquez'),
  ('Monte Plata', 'Monte Plata'),
  ('Monte Plata', 'Bayaguana'),
  ('Monte Plata', 'Peralvillo'),
  ('Monte Plata', 'Sabana Grande de Boyá'),
  ('Monte Plata', 'Yamasá'),
  ('Pedernales', 'Pedernales'),
  ('Pedernales', 'Oviedo'),
  ('Peravia', 'Baní'),
  ('Peravia', 'Nizao'),
  ('Puerto Plata', 'Puerto Plata'),
  ('Puerto Plata', 'Altamira'),
  ('Puerto Plata', 'Guananico'),
  ('Puerto Plata', 'Imbert'),
  ('Puerto Plata', 'Los Hidalgos'),
  ('Puerto Plata', 'Luperón'),
  ('Puerto Plata', 'Sosúa'),
  ('Puerto Plata', 'Villa Isabela'),
  ('Puerto Plata', 'Villa Montellano'),
  ('Samaná', 'Samaná'),
  ('Samaná', 'Las Terrenas'),
  ('Samaná', 'Sánchez'),
  ('San Cristóbal', 'San Cristóbal'),
  ('San Cristóbal', 'Bajos de Haina'),
  ('San Cristóbal', 'Cambita Garabito'),
  ('San Cristóbal', 'Los Cacaos'),
  ('San Cristóbal', 'Sabana Grande de Palenque'),
  ('San Cristóbal', 'San Gregorio de Nigua'),
  ('San Cristóbal', 'Villa Altagracia'),
  ('San Cristóbal', 'Yaguate'),
  ('San José de Ocoa', 'San José de Ocoa'),
  ('San José de Ocoa', 'Rancho Arriba'),
  ('San José de Ocoa', 'Sabana Larga'),
  ('San Juan', 'San Juan de la Maguana'),
  ('San Juan', 'Bohechío'),
  ('San Juan', 'El Cercado'),
  ('San Juan', 'Juan de Herrera'),
  ('San Juan', 'Las Matas de Farfán'),
  ('San Juan', 'Vallejuelo'),
  ('San Pedro de Macorís', 'San Pedro de Macorís'),
  ('San Pedro de Macorís', 'Consuelo'),
  ('San Pedro de Macorís', 'Guayacanes'),
  ('San Pedro de Macorís', 'Quisqueya'),
  ('San Pedro de Macorís', 'Ramón Santana'),
  ('San Pedro de Macorís', 'San José de Los Llanos'),
  ('Sánchez Ramírez', 'Cotuí'),
  ('Sánchez Ramírez', 'Cevicos'),
  ('Sánchez Ramírez', 'Fantino'),
  ('Sánchez Ramírez', 'La Mata'),
  ('Santiago', 'Santiago'),
  ('Santiago', 'Bisonó'),
  ('Santiago', 'Jánico'),
  ('Santiago', 'Licey al Medio'),
  ('Santiago', 'Puñal'),
  ('Santiago', 'Sabana Iglesia'),
  ('Santiago', 'San José de las Matas'),
  ('Santiago', 'Tamboril'),
  ('Santiago', 'Villa González'),
  ('Santiago Rodríguez', 'San Ignacio de Sabaneta'),
  ('Santiago Rodríguez', 'Los Almácigos'),
  ('Santiago Rodríguez', 'Monción'),
  ('Santo Domingo', 'Santo Domingo Este'),
  ('Santo Domingo', 'Boca Chica'),
  ('Santo Domingo', 'Los Alcarrizos'),
  ('Santo Domingo', 'Pedro Brand'),
  ('Santo Domingo', 'San Antonio de Guerra'),
  ('Santo Domingo', 'Santo Domingo Norte'),
  ('Santo Domingo', 'Santo Domingo Oeste'),
  ('Valverde', 'Mao'),
  ('Valverde', 'Esperanza'),
  ('Valverde', 'Laguna Salada'),
  ('Espaillat', 'San Víctor'),
  ('Peravia', 'Matanzas'),
  ('Santiago', 'Baitoa');

ALTER TABLE public.teams ADD COLUMN municipality text;
ALTER TABLE public.teams ADD CONSTRAINT swl_v59_team_municipality_catalog
  FOREIGN KEY (province, municipality)
  REFERENCES swl_private.v59_team_municipalities (province, municipality);
ALTER TABLE public.teams ADD CONSTRAINT swl_v59_team_municipality_province
  CHECK (municipality IS NULL OR province IS NOT NULL);

CREATE FUNCTION public.swl_v59_team_municipalities(p_province text)
RETURNS TABLE (municipality text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $catalog$
  SELECT c.municipality FROM swl_private.v59_team_municipalities c
  WHERE auth.uid() IS NOT NULL AND c.province = p_province
  ORDER BY c.municipality;
$catalog$;
REVOKE ALL ON FUNCTION public.swl_v59_team_municipalities(text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_team_municipalities(text) TO authenticated;
DO $dependency$
BEGIN
  IF (SELECT md5(prosrc) FROM pg_proc
      WHERE oid=to_regprocedure('public.swl_create_team(text,text)'))
      IS DISTINCT FROM '47a91d45c1d7cdb9d2559210df02780e'
  THEN RAISE EXCEPTION 'SWL_TEAM_CREATION_DEPENDENCY_DRIFT'; END IF;
END $dependency$;

CREATE FUNCTION public.swl_v59_create_team_with_municipality(
  p_name text, p_province text, p_municipality text
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $create_team$
DECLARE
  actor uuid := auth.uid();
  new_team uuid;
BEGIN
  IF actor IS NULL THEN
    RAISE EXCEPTION 'SWL_TEAM_AUTH_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (
    SELECT FROM swl_private.v59_team_municipalities c
    WHERE c.province = p_province AND c.municipality = p_municipality
  ) THEN
    RAISE EXCEPTION 'SWL_TEAM_LOCATION_INVALID' USING ERRCODE = '22023';
  END IF;

  new_team := public.swl_create_team(p_name, p_province);
  UPDATE public.teams
     SET municipality = p_municipality
   WHERE id = new_team AND created_by = actor;
  IF NOT FOUND THEN RAISE EXCEPTION 'SWL_TEAM_MUNICIPALITY_NOT_SAVED'; END IF;
  RETURN new_team;
END $create_team$;

REVOKE ALL ON FUNCTION public.swl_v59_create_team_with_municipality(text,text,text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_create_team_with_municipality(text,text,text)
  TO authenticated;
COMMIT;
