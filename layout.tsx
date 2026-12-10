import type { Metadata } from "next";
import { cookies } from "next/headers";
import "./globals.css";
import { LANG_COOKIE, parseLang, dirOf } from "@/lib/i18n";

export const metadata: Metadata = { title: "OURA PARFUM", description: "OURA PARFUM" };

export default function RootLayout({ children }: { children: React.ReactNode }) {
  const lang = parseLang(cookies().get(LANG_COOKIE)?.value);
  return (
    <html lang={lang} dir={dirOf(lang)}>
      <body className="bg-ink text-ivory antialiased">{children}</body>
    </html>
  );
}
