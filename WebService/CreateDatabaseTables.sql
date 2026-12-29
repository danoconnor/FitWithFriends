--
-- PostgreSQL database dump
--

-- Dumped from database version 16.9 (Debian 16.9-1.pgdg120+1)
-- Dumped by pg_dump version 16.0

-- Started on 2025-07-14 14:38:47 EDT

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- TOC entry 215 (class 1259 OID 16385)
-- Name: activity_summaries; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.activity_summaries (
    date date NOT NULL,
    calories_burned smallint NOT NULL,
    calories_goal smallint NOT NULL,
    exercise_time smallint NOT NULL,
    exercise_time_goal smallint NOT NULL,
    stand_time smallint NOT NULL,
    stand_time_goal smallint NOT NULL,
    user_id bytea NOT NULL,
    step_count integer DEFAULT 0 NOT NULL,
    distance_walking_running_meters integer DEFAULT 0 NOT NULL,
    flights_climbed integer DEFAULT 0 NOT NULL
);


ALTER TABLE public.activity_summaries OWNER TO postgres;

--
-- TOC entry 216 (class 1259 OID 16390)
-- Name: competitions; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.competitions (
    start_date date NOT NULL,
    end_date date NOT NULL,
    display_name text NOT NULL,
    access_token text NOT NULL,
    iana_timezone text NOT NULL,
    competition_id uuid NOT NULL,
    admin_user_id bytea NOT NULL,
    state smallint DEFAULT 1 NOT NULL,
    is_public boolean DEFAULT false NOT NULL,
    scoring_rules jsonb
);


ALTER TABLE public.competitions OWNER TO postgres;

--
-- TOC entry 217 (class 1259 OID 16396)
-- Name: oauth_clients; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.oauth_clients (
    redirect_uri text NOT NULL,
    client_id uuid NOT NULL,
    client_secret uuid NOT NULL
);


ALTER TABLE public.oauth_clients OWNER TO postgres;

--
-- TOC entry 218 (class 1259 OID 16401)
-- Name: oauth_tokens; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.oauth_tokens (
    refresh_token text NOT NULL,
    refresh_token_expires_on timestamp without time zone NOT NULL,
    user_id bytea NOT NULL,
    client_id uuid NOT NULL
);


ALTER TABLE public.oauth_tokens OWNER TO postgres;

--
-- TOC entry 219 (class 1259 OID 16406)
-- Name: push_tokens; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.push_tokens (
    user_id bytea NOT NULL,
    push_token text NOT NULL,
    platform smallint NOT NULL,
    app_install_id uuid NOT NULL
);


ALTER TABLE public.push_tokens OWNER TO postgres;

--
-- TOC entry 220 (class 1259 OID 16411)
-- Name: users; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.users (
    user_id bytea NOT NULL,
    first_name text NOT NULL,
    last_name text,
    max_active_competitions smallint DEFAULT 1 NOT NULL,
    is_pro boolean DEFAULT false NOT NULL,
    created_date date NOT NULL,
    apple_original_transaction_id text,
    subscription_expires_date timestamp,
    is_bot boolean DEFAULT false NOT NULL,
    preferred_timezone text
);


ALTER TABLE public.users OWNER TO postgres;

--
-- TOC entry 221 (class 1259 OID 16418)
-- Name: users_competitions; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.users_competitions (
    user_id bytea NOT NULL,
    competition_id uuid NOT NULL,
    final_points real,
    sent_processing_notification boolean DEFAULT false NOT NULL,
    sent_complete_notification boolean DEFAULT false NOT NULL
);


ALTER TABLE public.users_competitions OWNER TO postgres;

--
-- TOC entry 222 (class 1259 OID 16423)
-- Name: workouts; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.workouts (
    user_id bytea NOT NULL,
    start_date date NOT NULL,
    workout_type smallint NOT NULL,
    duration integer NOT NULL,
    distance double precision,
    unit smallint,
    calories_burned integer NOT NULL,
    start_time timestamp with time zone,
    workout_id bigint GENERATED ALWAYS AS IDENTITY,
    CONSTRAINT workouts_distance_unit_check CHECK ((distance IS NULL) = (unit IS NULL or unit = 0))
);


ALTER TABLE public.workouts OWNER TO postgres;

--
-- TOC entry 3245 (class 2606 OID 16429)
-- Name: push_tokens Primary Key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.push_tokens
    ADD CONSTRAINT "Primary Key" PRIMARY KEY (user_id, platform, app_install_id);


--
-- TOC entry 3239 (class 2606 OID 16431)
-- Name: oauth_clients oauth_clients_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.oauth_clients
    ADD CONSTRAINT oauth_clients_pkey PRIMARY KEY (client_id);


--
-- TOC entry 3237 (class 2606 OID 16433)
-- Name: competitions primary_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.competitions
    ADD CONSTRAINT primary_key PRIMARY KEY (competition_id);


--
-- TOC entry 3234 (class 2606 OID 16435)
-- Name: activity_summaries primary_key2; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.activity_summaries
    ADD CONSTRAINT primary_key2 PRIMARY KEY (date, user_id);


--
-- TOC entry 3243 (class 2606 OID 16437)
-- Name: oauth_tokens token_primary_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.oauth_tokens
    ADD CONSTRAINT token_primary_key PRIMARY KEY (refresh_token);


--
-- TOC entry 3251 (class 2606 OID 16439)
-- Name: users_competitions users_competitions_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.users_competitions
    ADD CONSTRAINT users_competitions_pkey PRIMARY KEY (user_id, competition_id);


--
-- TOC entry 3247 (class 2606 OID 16441)
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (user_id);


--
-- TOC entry 3253 (class 2606 OID 16443)
-- Name: workouts workouts_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.workouts
    ADD CONSTRAINT workouts_pkey PRIMARY KEY (workout_id);


--
-- TOC entry 3235 (class 1259 OID 16444)
-- Name: fki_admin_user_id_foreignkey; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX fki_admin_user_id_foreignkey ON public.competitions USING btree (admin_user_id);


--
-- TOC entry 3248 (class 1259 OID 16445)
-- Name: fki_competition_id_foreignkey; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX fki_competition_id_foreignkey ON public.users_competitions USING btree (competition_id);


--
-- TOC entry 3240 (class 1259 OID 16446)
-- Name: fki_oauth_tokens_client_id_fkey; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX fki_oauth_tokens_client_id_fkey ON public.oauth_tokens USING btree (client_id);


--
-- TOC entry 3241 (class 1259 OID 16447)
-- Name: fki_oauth_tokens_user_id_fkey; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX fki_oauth_tokens_user_id_fkey ON public.oauth_tokens USING btree (user_id);


--
-- TOC entry 3249 (class 1259 OID 16448)
-- Name: fki_user_id_foreignkey; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX fki_user_id_foreignkey ON public.users_competitions USING btree (user_id);


--
-- TOC entry 3255 (class 2606 OID 16449)
-- Name: competitions admin_user_id_foreignkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.competitions
    ADD CONSTRAINT admin_user_id_foreignkey FOREIGN KEY (admin_user_id) REFERENCES public.users(user_id) ON DELETE CASCADE;


--
-- TOC entry 3259 (class 2606 OID 16454)
-- Name: users_competitions competition_id_foreignkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.users_competitions
    ADD CONSTRAINT competition_id_foreignkey FOREIGN KEY (competition_id) REFERENCES public.competitions(competition_id) ON DELETE CASCADE;


--
-- TOC entry 3256 (class 2606 OID 16459)
-- Name: oauth_tokens oauth_tokens_client_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.oauth_tokens
    ADD CONSTRAINT oauth_tokens_client_id_fkey FOREIGN KEY (client_id) REFERENCES public.oauth_clients(client_id) ON DELETE CASCADE;


--
-- TOC entry 3257 (class 2606 OID 16464)
-- Name: oauth_tokens oauth_tokens_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.oauth_tokens
    ADD CONSTRAINT oauth_tokens_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(user_id) ON DELETE CASCADE;


--
-- TOC entry 3258 (class 2606 OID 16469)
-- Name: push_tokens userIdFKey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.push_tokens
    ADD CONSTRAINT "userIdFKey" FOREIGN KEY (user_id) REFERENCES public.users(user_id) ON DELETE CASCADE;


--
-- TOC entry 3261 (class 2606 OID 16474)
-- Name: workouts userId_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.workouts
    ADD CONSTRAINT "userId_fkey" FOREIGN KEY (user_id) REFERENCES public.users(user_id) ON DELETE CASCADE;


--
-- TOC entry 3260 (class 2606 OID 16479)
-- Name: users_competitions user_id_foreignkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.users_competitions
    ADD CONSTRAINT user_id_foreignkey FOREIGN KEY (user_id) REFERENCES public.users(user_id) ON DELETE CASCADE;


--
-- TOC entry 3254 (class 2606 OID 16484)
-- Name: activity_summaries user_id_foreignkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.activity_summaries
    ADD CONSTRAINT user_id_foreignkey FOREIGN KEY (user_id) REFERENCES public.users(user_id) ON DELETE CASCADE;


--
-- Performance indexes
--

-- activity_summaries: queries filter by user_id first then date range, but the PK is (date, user_id).
-- This index matches the actual query pattern used in competition standings calculations.
CREATE INDEX idx_activity_summaries_user_date ON public.activity_summaries USING btree (user_id, date);

-- workouts: the same workout sent twice is only saved once.
CREATE UNIQUE INDEX workouts_user_start_time_type_key ON public.workouts USING btree (user_id, start_time, workout_type);

-- workouts: standings read by user_id and then date range.
CREATE INDEX idx_workouts_user_date ON public.workouts USING btree (user_id, start_date);

-- users: GetUserByOriginalTransactionId does a full table scan without this index.
-- Called on every App Store subscription notification.
CREATE INDEX idx_users_apple_transaction_id ON public.users USING btree (apple_original_transaction_id);

-- competitions: GetCompetitionsInState filters on both columns (used by the daily archiving task).
CREATE INDEX idx_competitions_state_end_date ON public.competitions USING btree (state, end_date);

-- competitions: GetPublicCompetitions filters on both columns (hit on every public competitions list view).
CREATE INDEX idx_competitions_public_state ON public.competitions USING btree (is_public, state);

-- oauth_tokens: DeleteExpiredRefreshTokens filters on this column (runs daily).
CREATE INDEX idx_oauth_tokens_expires_on ON public.oauth_tokens USING btree (refresh_token_expires_on);


-- Completed on 2025-07-14 14:38:47 EDT

--
-- PostgreSQL database dump complete
--

