import { Capacitor, registerPlugin } from '@capacitor/core';
import type { InvoiceTemplateSettings } from '../types';

const systemPrinter = registerPlugin<{
  open(options: { html: string; widthMils: number; heightMils: number }): Promise<void>;
}>('SystemReceiptPrinter');

function paperLayout(size: InvoiceTemplateSettings['paperSize']) {
  switch (size) {
    case 'thermal_80': return { width: 80, printableWidth: 76, height: 0 };
    case 'a5': return { width: 148, printableWidth: 138, height: 210 };
    case 'a4': return { width: 210, printableWidth: 190, height: 297 };
    default: return { width: 58, printableWidth: 54, height: 0 };
  }
}

const receiptCss = `
.system-receipt{width:var(--receipt-width)!important;margin:0 auto!important;padding:4.5mm 1.7mm 3mm!important;box-sizing:border-box!important;background:#fff!important;color:#000!important;border:2px solid #000!important;border-radius:7px!important;box-shadow:none!important;font-size:12px!important;line-height:1.42!important}
.system-receipt *{box-sizing:border-box!important;color:#000!important;font-weight:900!important;text-shadow:none!important;filter:none!important;-webkit-font-smoothing:none!important}
.system-receipt .receipt-generator{font-size:20px!important;font-weight:900!important;border:2px solid #000!important;padding:7px 4px!important;border-radius:8px!important}
.system-receipt .receipt-title{font-size:15px!important;font-weight:900!important}
.system-receipt .receipt-name{font-size:17px!important;font-weight:900!important}
.system-receipt .receipt-payment{font-size:16px!important;font-weight:900!important}
.system-receipt .receipt-total{font-size:14px!important;font-weight:900!important;border:2px solid #000!important;padding:6px 4px!important}
.system-receipt .receipt-total .receipt-amount{font-size:22px!important;line-height:1.15!important}
.system-receipt .receipt-brand{font-size:20px!important;font-weight:900!important}
.system-receipt .receipt-system-brand,
.system-receipt .receipt-generator,
.system-receipt .receipt-total,
.system-receipt .text-center { text-align: center; }
.system-receipt .receipt-logo{width:12mm!important;height:12mm!important;object-fit:contain!important;display:block!important;margin:0 auto!important}
.system-receipt .receipt-system-name{font-size:20px!important;font-weight:900!important}
.system-receipt svg{display:none!important}
.system-receipt .receipt-row{display:flex!important;justify-content:space-between!important;gap:8px!important;padding:4px 0!important;border-bottom:1px dotted #777!important}
.system-receipt .receipt-label{font-weight:900!important;color:#000!important;min-width:0;overflow-wrap:anywhere}
.system-receipt .receipt-value{font-weight:900!important;color:#000!important;text-align:left!important;flex-shrink:0;max-width:53%;overflow-wrap:anywhere}
.system-receipt .receipt-divider{border-top:1px dashed #000!important;margin:7px 0!important}
.system-receipt .receipt-qr{display:block!important;width:27mm!important;height:27mm!important;object-fit:contain!important;margin:2mm auto 1mm!important}
.system-receipt .receipt-hide-print{display:none!important}
`;

function prepareReceipt(receipt: HTMLElement, size: InvoiceTemplateSettings['paperSize']) {
  const paper = paperLayout(size);
  const sheet = document.createElement('div');
  sheet.id = 'moldatk-system-print-sheet';
  sheet.style.cssText = 'position:fixed;left:-12000px;top:0;pointer-events:none;background:white;color:black';
  sheet.style.width = `${paper.width}mm`;
  sheet.style.fontFamily = 'Arial, Tahoma, sans-serif';
  sheet.style.setProperty('--receipt-width', `${paper.printableWidth}mm`);
  const copy = receipt.cloneNode(true) as HTMLElement;
  copy.removeAttribute('id');
  copy.className = 'system-receipt';
  copy.setAttribute('dir', 'rtl');
  const sourceImages = receipt.querySelectorAll('img');
  copy.querySelectorAll('img').forEach((image, index) => {
    const source = sourceImages[index];
    if (!source) return;
    image.src = source.currentSrc || source.src;
    if (image.src.startsWith('data:') || !source.complete || !source.naturalWidth) return;
    try {
      const canvas = document.createElement('canvas');
      canvas.width = Math.min(source.naturalWidth, 256);
      canvas.height = Math.max(1, Math.round(source.naturalHeight * canvas.width / source.naturalWidth));
      const painter = canvas.getContext('2d');
      if (painter) {
        painter.drawImage(source, 0, 0, canvas.width, canvas.height);
        image.src = canvas.toDataURL();
      }
    } catch {
      // The browser print path can still use the original image URL.
    }
  });
  const style = document.createElement('style');
  style.textContent = receiptCss;
  sheet.append(style, copy);
  document.getElementById(sheet.id)?.remove();
  document.body.append(sheet);
  const height = paper.height || Math.max(40, Math.ceil(copy.scrollHeight * 25.4 / 96) + 3);
  return { sheet, copy, width: paper.width, printableWidth: paper.printableWidth, height };
}

export function printReceiptUsingSystem(
  receipt: HTMLElement,
  size: InvoiceTemplateSettings['paperSize'],
): Promise<void> {
  const { sheet, copy, width, printableWidth, height } = prepareReceipt(receipt, size);
  if (Capacitor.getPlatform() === 'android') {
    sheet.remove();
    const html = `<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8"><style>
      @page{size:${width}mm ${height}mm;margin:0}
      html,body{margin:0;background:white;font-family:Arial,Tahoma,sans-serif;--receipt-width:${printableWidth}mm}
      ${receiptCss}</style><body>${copy.outerHTML}</body></html>`;
    return systemPrinter.open({
      html,
      widthMils: Math.round(width * 1000 / 25.4),
      heightMils: Math.round(height * 1000 / 25.4),
    });
  }

  const printStyle = document.createElement('style');
  printStyle.textContent = `@media print {
    @page { size: ${width}mm ${height}mm; margin: 0; }
    html,body { margin: 0 !important; padding: 0 !important; height: auto !important; overflow: visible !important; background: white !important; }
    body > :not(#moldatk-system-print-sheet) { display: none !important; }
    #moldatk-system-print-sheet { position: static !important; width: ${width}mm !important; margin: 0 auto; font-family: Arial, Tahoma, sans-serif; }
  }`;
  sheet.append(printStyle);
  const cleanup = () => sheet.remove();
  window.addEventListener('afterprint', cleanup, { once: true });
  try {
    window.print();
    return Promise.resolve();
  } catch (error) {
    window.removeEventListener('afterprint', cleanup);
    cleanup();
    return Promise.reject(error);
  }
}
