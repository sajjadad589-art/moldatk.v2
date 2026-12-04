# Maram APK ↔ PWA acceptance (synthetic)
Use a separate PWA origin with `vite build --mode maram-pilot` and the same HTTPS endpoint and public key as the mobile pilot. Never attach the existing production PWA or its browser storage to this origin. Verify tenant and RPC catalog on Maram first.
1. Create a uniquely named synthetic subscriber from PWA; refresh that generator's list in APK; confirm identical server row ID.
2. Edit one agreed field in APK; refresh PWA and check the same row/field. APK creation/profile capabilities require separate verification of the staging RPC, then explicit feature enablement.
3. Disconnect each client in turn. For supported changes, verify local pending status, reconnect, and confirm that the other client sees just one record. Test closing and reopening separately; do not infer it works from staying open.
4. Separately test a payment, duplicate retries, an update conflict, cross-generator isolation, and no reappearance after logout before considering a release.
