import type { MetadataRoute } from "next";

export default function manifest(): MetadataRoute.Manifest {
  return {
    name: "Liga de Básquetbol de Sahuayo",
    short_name: "Liga Básquet",
    description: "Calendario, resultados, tabla y partidos en vivo de la liga.",
    lang: "es-MX",
    start_url: "/",
    display: "standalone",
    background_color: "#fff7ed",
    theme_color: "#c2410c",
    icons: [
      { src: "/icono-192.png", sizes: "192x192", type: "image/png" },
      { src: "/icono-512.png", sizes: "512x512", type: "image/png" },
      { src: "/icono-512.png", sizes: "512x512", type: "image/png", purpose: "maskable" },
      { src: "/icono.svg", sizes: "any", type: "image/svg+xml" },
    ],
  };
}
