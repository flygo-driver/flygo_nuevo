import { PDFDocument, StandardFonts, type PDFFont, rgb } from "pdf-lib";
import QRCode from "qrcode";

import { EMPRESA_EMISOR_LEGAL } from "./empresa_emisor_legal.js";
import type { FacturaEmitida } from "./tipos.js";

export interface DatosPdfEcf {
  factura: FacturaEmitida;
  qrUrl: string;
  rncEmisor: string;
  rncComprador?: string;
  concepto?: string;
  fechaFirma?: string;
}

const PAGE_WIDTH = 595;
const PAGE_HEIGHT = 842;
const MARGIN = 48;
const CONTENT_WIDTH = PAGE_WIDTH - MARGIN * 2;

function wrapText(
  text: string,
  font: PDFFont,
  size: number,
  maxWidth: number,
): string[] {
  const words = text.split(/\s+/).filter(Boolean);
  const lines: string[] = [];
  let current = "";
  for (const word of words) {
    const trial = current ? `${current} ${word}` : word;
    if (font.widthOfTextAtSize(trial, size) <= maxWidth) {
      current = trial;
    } else {
      if (current) lines.push(current);
      current = word;
    }
  }
  if (current) lines.push(current);
  return lines;
}

function drawWrapped(
  page: ReturnType<PDFDocument["addPage"]>,
  font: PDFFont,
  text: string,
  x: number,
  yStart: number,
  size: number,
  maxWidth: number,
  lineGap = 3,
): number {
  let y = yStart;
  for (const line of wrapText(text, font, size, maxWidth)) {
    page.drawText(line, {
      x,
      y,
      size,
      font,
      color: rgb(0.15, 0.15, 0.15),
    });
    y -= size + lineGap;
  }
  return y;
}

/**
 * PDF del e-CF con el QR generado por `qrcode` (PNG) e incrustado con pdf-lib.
 * Generador de respaldo (emisión en producción usa PDF de Pronesoft).
 */
export async function generarPdfEcf(datos: DatosPdfEcf): Promise<Uint8Array> {
  const qrUrl = datos.qrUrl.trim();
  if (!qrUrl) throw new Error("El PDF requiere la URL del QR");

  const png = await QRCode.toBuffer(qrUrl, {
    type: "png",
    errorCorrectionLevel: "M",
    margin: 1,
    width: 280,
  });

  const doc = await PDFDocument.create();
  const page = doc.addPage([PAGE_WIDTH, PAGE_HEIGHT]);
  const font = await doc.embedFont(StandardFonts.Helvetica);
  const fontBold = await doc.embedFont(StandardFonts.HelveticaBold);
  const qr = await doc.embedPng(png);

  const factura = datos.factura;
  const concepto =
    datos.concepto?.trim() || "Comisión por intermediación de transporte";

  const headerSize = 10;
  let y = PAGE_HEIGHT - MARGIN;

  const headerLine = (text: string, bold = false) => {
    page.drawText(text, {
      x: MARGIN,
      y,
      size: headerSize,
      font: bold ? fontBold : font,
      color: rgb(0.05, 0.05, 0.05),
    });
    y -= headerSize + 5;
  };

  headerLine(EMPRESA_EMISOR_LEGAL.razonSocial, true);
  headerLine(`RNC: ${EMPRESA_EMISOR_LEGAL.rnc}`);
  headerLine(`Registro Mercantil: ${EMPRESA_EMISOR_LEGAL.registroMercantil}`);
  headerLine(EMPRESA_EMISOR_LEGAL.direccionLinea);
  y -= 6;

  const linea = (texto: string, bold = false, size = 12) => {
    page.drawText(texto, {
      x: MARGIN,
      y,
      size,
      font: bold ? fontBold : font,
      color: rgb(0.05, 0.05, 0.05),
    });
    y -= size + 8;
  };

  linea("Comprobante fiscal electrónico", true, 16);
  linea(`e-NCF: ${factura.encf || "pendiente"}`, true, 13);
  linea(`Tipo: ${factura.tipo}`);
  linea(`RNC emisor: ${datos.rncEmisor.trim()}`);
  if (factura.tipo === "E31" && (datos.rncComprador ?? "").trim()) {
    linea(`RNC comprador: ${datos.rncComprador!.trim()}`);
  }
  linea(`Concepto: ${concepto}`);
  linea(`Comisión: RD$ ${factura.montoComision.toFixed(2)}`);
  linea(`ITBIS 18%: RD$ ${factura.itbis.toFixed(2)}`);
  linea(`Total: RD$ ${factura.totalFactura.toFixed(2)}`, true);
  linea(`Código de seguridad: ${factura.securityCode.slice(0, 6)}`);
  linea(`Fecha de emisión: ${factura.fecha}`);
  if ((datos.fechaFirma ?? "").trim()) {
    linea(`Fecha de firma: ${datos.fechaFirma!.trim()}`);
  }
  linea(`Estado DGII: ${factura.estadoDGII || "enviado"}`);

  y -= 8;
  if (y > 220) {
    page.drawImage(qr, { x: MARGIN, y: y - 160, width: 140, height: 140 });
  }

  const footerSize = 8.5;
  const footerY = MARGIN + footerSize * 2;
  drawWrapped(
    page,
    font,
    EMPRESA_EMISOR_LEGAL.pieIntermediacionTecnologica,
    MARGIN,
    footerY + 72,
    footerSize,
    CONTENT_WIDTH,
    2,
  );

  return doc.save();
}