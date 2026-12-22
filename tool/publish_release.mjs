// Publishes a built app to Firebase Storage for in-app updates.
//
//   node tool/publish_release.mjs --print-bucket
//   node tool/publish_release.mjs --app public --apk a.apk --arm32 b.apk \
//        --version-name 1.0.0 --version-code 42 --notes-file release_notes.txt
//
// Needs FIREBASE_SERVICE_ACCOUNT (the service-account JSON). Optional
// FIREBASE_STORAGE_BUCKET; otherwise the project's default bucket is found.
// Writes app-releases/<app>/<code>/*.apk and app-releases/<app>.json. The JSON
// keeps one fixed download token so the URL baked into the apps never changes.
import { readFileSync } from 'node:fs';
import { createHash, randomUUID } from 'node:crypto';
import { basename } from 'node:path';
import { initializeApp, cert } from 'firebase-admin/app';
import { getStorage } from 'firebase-admin/storage';


const args = Object.fromEntries(
    process.argv.slice(2).reduce((acc, a, i, all) => {
        if (a.startsWith('--')) acc.push([a.slice(2), all[i + 1] && !all[i + 1].startsWith('--') ? all[i + 1] : 'true']);
        return acc;
    }, [])
);

const sa = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT || '{}');
if (!sa.project_id) {
    console.error('FIREBASE_SERVICE_ACCOUNT is missing or invalid.');
    process.exit(1);
}
initializeApp({ credential: cert(sa) });

// The manifest's download token is derived from the project ID, so it stays the
// same between runs (the apps are built with this URL). It only allows reading
// the public release manifest, which every app user downloads anyway.
const manifestToken = (() => {
    const h = createHash('sha256').update(`aef-app-releases:${sa.project_id}`).digest('hex');
    return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-a${h.slice(17, 20)}-${h.slice(20, 32)}`;
})();

async function findBucket() {
    const names = [process.env.FIREBASE_STORAGE_BUCKET, `${sa.project_id}.firebasestorage.app`, `${sa.project_id}.appspot.com`].filter(Boolean);
    for (const name of names) {
        try {
            const [exists] = await getStorage().bucket(name).exists();
            if (exists) return name;
        } catch { /* try the next name */ }
    }
    throw new Error('No Storage bucket found. Set FIREBASE_STORAGE_BUCKET.');
}

const urlFor = (bucket, path, token) => `https://firebasestorage.googleapis.com/v0/b/${bucket}/o/${encodeURIComponent(path)}?alt=media&token=${token}`;

async function upload(bucket, localPath, dest, contentType) {
    const token = randomUUID();
    const data = readFileSync(localPath);
    await getStorage().bucket(bucket).file(dest).save(data, {
        resumable: false,
        metadata: { contentType, cacheControl: 'public, max-age=31536000', metadata: { firebaseStorageDownloadTokens: token } },
    });
    return { url: urlFor(bucket, dest, token), sha256: createHash('sha256').update(data).digest('hex') };
}

const bucket = await findBucket();
if (args['print-bucket']) {
    // The manifest URL the apps are built with; {app} becomes public or admin.
    console.log(urlFor(bucket, 'app-releases/{app}.json', manifestToken).replace('%7Bapp%7D', '{app}'));
    process.exit(0);
}

const app = args.app;
if (!['public', 'admin'].includes(app) || !args.apk || !args['version-code']) {
    console.error('Usage: --app public|admin --apk file [--arm32 file] --version-code N [--version-name x.y.z] [--notes-file f] [--min-version-code N]');
    process.exit(1);
}
const code = Number(args['version-code']);
const dir = `app-releases/${app}/${code}`;
const arm64 = await upload(bucket, args.apk, `${dir}/${basename(args.apk)}`, 'application/vnd.android.package-archive');
const arm32 = args.arm32 ? await upload(bucket, args.arm32, `${dir}/${basename(args.arm32)}`, 'application/vnd.android.package-archive') : null;

// Keep the previous minimum unless a new one is given.
const manifestFile = getStorage().bucket(bucket).file(`app-releases/${app}.json`);
let previous = {};
try {
    const [buf] = await manifestFile.download();
    previous = JSON.parse(buf.toString());
} catch { /* first release */ }

let notes = '';
try { notes = readFileSync(args['notes-file'] || 'release_notes.txt', 'utf8').trim(); } catch { /* none */ }

const manifest = {
    versionCode: code,
    versionName: args['version-name'] || '',
    notes,
    apkUrl: arm64.url,
    sha256: arm64.sha256,
    arm32Url: arm32?.url ?? null,
    arm32Sha256: arm32?.sha256 ?? null,
    // Every release is required (owner, 22 Dec 2026): older builds must update
    // before they can be used. Pass --optional to publish a skippable update.
    minVersionCode: Number(args['min-version-code'] ?? (args.optional === 'true' ? previous.minVersionCode ?? 0 : code)),
    publishedAt: new Date().toISOString(),
};
await manifestFile.save(JSON.stringify(manifest, null, 2), {
    resumable: false,
    metadata: { contentType: 'application/json', cacheControl: 'no-cache, max-age=0', metadata: { firebaseStorageDownloadTokens: manifestToken } },
});
console.log(`Published ${app} ${manifest.versionName} (${code}) to ${bucket}`);
console.log(`Download (arm64): ${arm64.url}`);
