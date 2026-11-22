// A small EXIF reader: just enough to pull where and when a phone photo was taken,
// so a case can pin itself. Returns nulls for anything it can't find.

/**
 * @param {Blob} file
 * @returns {Promise<{ lat: number | null, lng: number | null, date: string | null }>}
 */
export async function readExif(file) {
	const empty = { lat: null, lng: null, date: null };
	try {
		const view = new DataView(await file.slice(0, 256 * 1024).arrayBuffer());
		if (view.byteLength < 4 || view.getUint16(0) !== 0xffd8) return empty;

		// Walk the JPEG segments to the APP1 "Exif" block.
		let pos = 2;
		let tiff = -1;
		while (pos + 4 <= view.byteLength) {
			if (view.getUint8(pos) !== 0xff) break;
			const marker = view.getUint8(pos + 1);
			const size = view.getUint16(pos + 2);
			if (
				marker === 0xe1 &&
				pos + 10 <= view.byteLength &&
				view.getUint32(pos + 4) === 0x45786966
			) {
				tiff = pos + 10;
				break;
			}
			if (marker === 0xda) break; // image data starts; no EXIF ahead
			pos += 2 + size;
		}
		if (tiff < 0 || tiff + 8 > view.byteLength) return empty;

		const order = view.getUint16(tiff);
		if (order !== 0x4949 && order !== 0x4d4d) return empty;
		const le = order === 0x4949;
		const u16 = (/** @type {number} */ o) => view.getUint16(o, le);
		const u32 = (/** @type {number} */ o) => view.getUint32(o, le);

		/**
		 * Reads an IFD into a map of tag → entry offset.
		 * @param {number} offset relative to the TIFF header
		 */
		const readIfd = (offset) => {
			/** @type {Map<number, number>} */
			const tags = new Map();
			const start = tiff + offset;
			if (offset <= 0 || start + 2 > view.byteLength) return tags;
			const count = u16(start);
			for (let i = 0; i < count; i++) {
				const entry = start + 2 + i * 12;
				if (entry + 12 > view.byteLength) break;
				tags.set(u16(entry), entry);
			}
			return tags;
		};

		/** Three rationals (deg, min, sec) → decimal degrees. @param {number} entry */
		const degrees = (entry) => {
			const at = tiff + u32(entry + 8);
			if (u16(entry + 2) !== 5 || u32(entry + 4) !== 3 || at + 24 > view.byteLength) return null;
			let total = 0;
			for (let i = 0; i < 3; i++) {
				const den = u32(at + i * 8 + 4);
				if (den === 0) return null;
				total += u32(at + i * 8) / den / 60 ** i;
			}
			return total;
		};

		/** @param {number} entry */
		const firstChar = (entry) => String.fromCharCode(view.getUint8(entry + 8));

		const ifd0 = readIfd(u32(tiff + 4));
		let lat = null;
		let lng = null;
		let date = null;

		const gpsPointer = ifd0.get(0x8825);
		if (gpsPointer !== undefined) {
			const gps = readIfd(u32(gpsPointer + 8));
			const latRef = gps.get(1);
			const latVal = gps.get(2);
			const lngRef = gps.get(3);
			const lngVal = gps.get(4);
			if (latRef && latVal && lngRef && lngVal) {
				const la = degrees(latVal);
				const lo = degrees(lngVal);
				if (la !== null && lo !== null && la <= 90 && lo <= 180 && !(la === 0 && lo === 0)) {
					lat = firstChar(latRef) === 'S' ? -la : la;
					lng = firstChar(lngRef) === 'W' ? -lo : lo;
				}
			}
		}

		const exifPointer = ifd0.get(0x8769);
		if (exifPointer !== undefined) {
			const taken = readIfd(u32(exifPointer + 8)).get(0x9003); // DateTimeOriginal
			if (taken !== undefined && u32(taken + 4) >= 10) {
				const at = tiff + u32(taken + 8);
				if (at + 10 <= view.byteLength) {
					let text = '';
					for (let i = 0; i < 10; i++) text += String.fromCharCode(view.getUint8(at + i));
					const m = /^(\d{4}):(\d{2}):(\d{2})$/.exec(text);
					if (m && m[1] !== '0000') date = `${m[1]}-${m[2]}-${m[3]}`;
				}
			}
		}

		return { lat, lng, date };
	} catch {
		return empty;
	}
}
