import { createRoot } from "react-dom/client";
import { ThunderIDProvider } from "@thunderid/react";
import "@fontsource/barlow/400.css"; import "@fontsource/barlow/500.css"; import "@fontsource/barlow/600.css"; import "@fontsource/barlow/700.css";
import "@fontsource/barlow-condensed/600.css"; import "@fontsource/barlow-condensed/700.css"; import "@fontsource/barlow-condensed/800.css";
import "./styles.css";
import { App } from "./App";
import { RESOURCE } from "./lib";

const SCOPES = "openid profile catalog:read booking:read booking:request booking:manage booking:confirm quote:read quote:draft quote:send quote:accept damage:read damage:assess damage:charge maintenance:read maintenance:plan machine:ground invoice:read invoice:draft invoice:issue credit:change logistics:read logistics:plan logistics:drive route:dispatch inspection:record customer:read customer:admin approval:decide audit:read";
createRoot(document.getElementById("root")!).render(
  <ThunderIDProvider baseUrl={`${location.protocol}//id.nordvik.localhost:${location.port}`} clientId="nordvik-portal" scopes={SCOPES.split(" ")}
    afterSignInUrl={location.origin + "/"} afterSignOutUrl={location.origin + "/"} signInOptions={{ resource: RESOURCE }} tokenRequest={{ params: { resource: RESOURCE } }}>
    <App />
  </ThunderIDProvider>,
);
