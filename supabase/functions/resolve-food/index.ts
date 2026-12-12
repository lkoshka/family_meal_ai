import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export default {
  fetch: withSupabase(
    { auth: ["publishable", "secret"] },
    async (req) => {
      if (req.method === "OPTIONS") {
        return new Response(null, {
          status: 204,
          headers: corsHeaders,
        });
      }

      if (req.method !== "POST") {
        return Response.json(
          { error: "Method not allowed" },
          {
            status: 405,
            headers: corsHeaders,
          },
        );
      }

      let body: unknown;

      try {
        body = await req.json();
      } catch {
        return Response.json(
          { error: "Invalid JSON body" },
          {
            status: 400,
            headers: corsHeaders,
          },
        );
      }

      const name =
        typeof body === "object" &&
          body !== null &&
          "name" in body &&
          typeof body.name === "string"
          ? body.name.trim()
          : "";

      if (name.length === 0) {
        return Response.json(
          { error: "Food name is required" },
          {
            status: 400,
            headers: corsHeaders,
          },
        );
      }

      return Response.json(
        {
          inputName: name,
          status: "pending",
        },
        {
          headers: corsHeaders,
        },
      );
    },
  ),
};