// Shrinks a photo in the browser before upload. Phone photos are several megabytes;
// a 2000px JPEG is plenty for a case file. Re-encoding also drops EXIF, so the stored
// photo carries no location beyond the pin you chose.

/**
 * @param {File} file
 * @param {number} [maxSide]
 * @param {number} [quality]
 * @returns {Promise<File>} the smaller file, or the original if it can't be processed
 */
export async function downscale(file, maxSide = 2000, quality = 0.86) {
	try {
		const bitmap = await createImageBitmap(file, { imageOrientation: 'from-image' });
		const scale = Math.min(1, maxSide / Math.max(bitmap.width, bitmap.height));
		const width = Math.round(bitmap.width * scale);
		const height = Math.round(bitmap.height * scale);
		const canvas = document.createElement('canvas');
		canvas.width = width;
		canvas.height = height;
		const ctx = canvas.getContext('2d');
		if (!ctx) return file;
		// JPEG has no alpha; flatten transparent PNGs onto white rather than black.
		ctx.fillStyle = '#fff';
		ctx.fillRect(0, 0, width, height);
		ctx.drawImage(bitmap, 0, 0, width, height);
		bitmap.close();
		/** @type {Blob | null} */
		const blob = await new Promise((done) => canvas.toBlob(done, 'image/jpeg', quality));
		if (!blob) return file;
		// Keep the original when re-encoding didn't help and it was already small.
		if (scale === 1 && blob.size >= file.size && file.type === 'image/jpeg') return file;
		return new File([blob], file.name.replace(/\.[^.]*$/, '') + '.jpg', { type: 'image/jpeg' });
	} catch {
		return file;
	}
}
