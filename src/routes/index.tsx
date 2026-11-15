import { createFileRoute } from "@tanstack/react-router";

export const Route = createFileRoute("/")({
  head: () => ({
    meta: [
      { title: "Creator Ai — Mobile App Service" },
      { name: "description", content: "Services for the Creator Ai Android image, video and creative chat app." },
      { property: "og:title", content: "Creator Ai — Mobile App Service" },
      { property: "og:description", content: "Services for the Creator Ai Android image, video and creative chat app." },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary" },
    ],
  }),
  component: Index,
});

function Index() {
  return null;
}
