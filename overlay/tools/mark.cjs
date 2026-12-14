// Minbcraft 1.3. Keep in-app artwork identical to the existing iPhone icon.
const fs=require("node:fs");
const source="Natives/Assets.xcassets/AppIcon-Light.appiconset/1024x1024.png";
for(const path of ["Natives/resources/MinbMark.png","Natives/Assets.xcassets/DefaultProfile.imageset/256x256-Transparent.png"])
    fs.copyFileSync(source,path);
