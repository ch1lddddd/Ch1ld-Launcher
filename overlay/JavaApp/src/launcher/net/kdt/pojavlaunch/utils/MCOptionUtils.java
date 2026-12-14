package net.kdt.pojavlaunch.utils;

import java.util.*;
import java.io.*;

import net.kdt.pojavlaunch.*;

public class MCOptionUtils
{
    private static List<String> mLineList;
    
    public static void load() {
        if (mLineList == null) {
            mLineList = new ArrayList<String>();
        } else {
            mLineList.clear();
        }
        
        try {
            BufferedReader reader = new BufferedReader(new FileReader(Tools.DIR_GAME_PROFILE + "/options.txt"));
            String line;
            while ((line = reader.readLine()) != null) {
                mLineList.add(line);
            }
            reader.close();
        } catch (IOException e) {
            System.err.println("Could not load options.txt");
            e.printStackTrace();
        }
    }
    
    public static void set(String key, String value) {
        for (int i = 0; i < mLineList.size(); i++) {
            String line = mLineList.get(i);
            if (line.startsWith(key + ":")) {
                mLineList.set(i, key + ":" + value);
                return;
            }
        }
        
        mLineList.add(key + ":" + value);
    }

    public static void setDefault(String key, String value) {
        if (get(key) == null) {
            mLineList.add(key + ":" + value);
        }
    }

    public static String get(String key){
        if (mLineList == null){
            load();
        }
        for (int i = 0; i < mLineList.size(); i++) {
            String line = mLineList.get(i);
            if (line.startsWith(key + ":")) {
                String value = mLineList.get(i);
                return value.substring(value.indexOf(":")+1);
            }
        }
        return null;
    }

    // One-time migration from 26.4 defaults. Keep customized values and
    // never override subsequent edits made in Minecraft's video settings.
    public static void zeroDefaults() {
        String[][] settings={
            {"maxFps","120","30"}, {"biomeBlendRadius","2","0"},
            {"ao","true","false"}, {"entityShadows","true","false"},
            {"renderClouds","\"true\"","\"false\""}, {"particles","1","2"},
            {"entityDistanceScaling","1.0","0.5"}, {"menuBackgroundBlurriness","5","0"},
            {"weatherRadius","10","3"}, {"chunkSectionFadeInTime","0.75","0.0"}
        };
        for (String[] entry : settings) {
            String value=get(entry[0]);
            if (value==null || value.equals(entry[1])) set(entry[0],entry[2]);
        }
    }

    public static boolean save() {
        StringBuilder result = new StringBuilder();
        for (int i = 0; i < mLineList.size(); i++) {
            result.append(mLineList.get(i));
            if (i + 1 < mLineList.size()) {
                result.append("\n");
            }
        }
        
        try {
            Tools.write(Tools.DIR_GAME_PROFILE + "/options.txt", result.toString());
        } catch (IOException e) {
            mLineList=null;
            System.err.println("Could not save options.txt");
            e.printStackTrace();
            return false;
        }
        mLineList = null;
        return true;
    }
}
