import type { Metadata } from "next";
import localFont from "next/font/local";
import { siteConfig, socialLinks } from "@/config/site";
import "./globals.css";

const readingFont = localFont({
  src: "./fonts/cormorant-garamond.ttf",
  variable: "--font-reading",
  weight: "300 700",
  display: "swap",
});

const labelFont = localFont({
  src: "./fonts/ibm-plex-mono.ttf",
  variable: "--font-labels",
  weight: "400",
  display: "swap",
});

export const metadata: Metadata = {
  title: siteConfig.name,
  description: siteConfig.tagline,
  metadataBase: new URL(siteConfig.url),
  openGraph: {
    title: siteConfig.name,
    description: siteConfig.tagline,
    url: siteConfig.url,
    siteName: siteConfig.name,
    locale: "en_US",
    type: "website",
  },
};

const personJsonLd = {
  "@context": "https://schema.org",
  "@type": "Person",
  name: siteConfig.name,
  url: siteConfig.url,
  description: siteConfig.tagline,
  jobTitle: siteConfig.role,
  sameAs: [socialLinks.github, socialLinks.linkedin],
  affiliation: [
    {
      "@type": "Organization",
      name: "AI Tinkerers İzmir",
    },
    {
      "@type": "CollegeOrUniversity",
      name: "İzmir Kâtip Çelebi University",
    },
  ],
  knowsAbout: [
    "AI Agents",
    "Developer Tools",
    "SaaS",
    "Open Source",
    "Electrical and Electronics Engineering",
  ],
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="en">
      <body
        className={`${readingFont.variable} ${labelFont.variable} antialiased`}
      >
        <script
          type="application/ld+json"
          dangerouslySetInnerHTML={{
            __html: JSON.stringify(personJsonLd).replace(/</g, "\\u003c"),
          }}
        />
        {children}
      </body>
    </html>
  );
}
