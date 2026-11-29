-- Diseño parcial para revisión. No ejecutar en LAB ni en producción.
BEGIN;
CREATE TABLE swl_private.v57_cl_reconstruction_evidence (
  game_id uuid NOT NULL REFERENCES public.swl_live_games(id),
  event_version bigint NOT NULL CHECK (event_version >= 0),
  review_version bigint NOT NULL CHECK (review_version >= event_version),
  actor_id uuid NOT NULL,
  schema_version smallint NOT NULL CHECK (schema_version = 1),
  facts jsonb NOT NULL CHECK (jsonb_typeof(facts) = 'object'),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (game_id, event_version, review_version)
);
ALTER TABLE swl_private.v57_cl_reconstruction_evidence ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE swl_private.v57_cl_reconstruction_evidence
  FROM PUBLIC, anon, authenticated;

-- Las RPC futuras validan el evento y el actor y conservan las revisiones.
-- La tabla no habilita ninguna ruta de lectura o escritura en el cliente.
ROLLBACK;
