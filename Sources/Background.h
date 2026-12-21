#pragma once
#include "Tracking.h"
#include <math.h>
#include <stdint.h>
#include <stdlib.h>

// Estimate horizontal translation from small, textured patches outside people.
// Reject ambiguous or inconsistent matches instead of guessing a pan.
enum { BW=192, BH=108 };
typedef struct { uint8_t gray[BW*BH]; double stamp; } Background;

static inline bool sceneShift(const uint8_t *old,const uint8_t *image,const Box *boxes,int n,double *dx){
    int votes[21]={0},total=0;
    for(int y=15;y<BH-10;y+=19)for(int x=17;x<BW-13;x+=26){
        bool skip=false;
        for(int i=0;i<n;i++){
            Box b=boxes[i];
            if(fabs(b.x-x/(double)BW)<b.w*.5+.05 && fabs(b.y-y/(double)BH)<b.h*.5+.07){skip=true;break;}
        }
        if(skip)continue;
        int idx=y*BW+x,min=255,max=0;
        for(int k=-3;k<=3;k++)for(int l=-3;l<=3;l++){
            int v=image[idx+k*BW+l];
            if(v<min)min=v;
            if(v>max)max=v;
        }
        if(max-min<32)continue;
        int best=15000,second=15000,motion=0;
        for(int u=-10;u<=10;u++){
            int column=15000;
            for(int v=-4;v<=4;v++){
                int sum=0;
                for(int k=-3;k<=3 && sum<column;k++){
                    int p=idx+k*BW;
                    for(int l=-3;l<=3;l++)sum+=abs(image[p+l]-old[p+l-u-v*BW]);
                }
                if(sum<column)column=sum;
            }
            if(column<best){second=best;best=column;motion=u;}
            else if(column<second)second=column;
        }
        if(best>49*18 || second<best*1.18+42)continue;
        votes[motion+10]++;total++;
    }
    int winner=0;
    for(int i=1;i<21;i++)if(votes[i]>votes[winner])winner=i;
    if(total<4 || votes[winner]*2<=total)return false;
    *dx=(winner-10)/(double)BW;
    return true;
}
