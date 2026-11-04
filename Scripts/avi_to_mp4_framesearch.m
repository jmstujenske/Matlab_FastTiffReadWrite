function avi_to_mp4_framesearch(name,outputdir)
%avi_to_mp4_framesearch(name)
%assumes uncompressed avi in uint8 format

[folder,file_name,ext]=fileparts(name);
if nargin<2
    outputdir=folder;
end
name=fullfile(folder,file_name);

% fid=fopen([name,'.avi']);
% raw_data=fread(fid,inf,'uint8');
% raw_data=uint8(raw_data);
% fclose(fid);
fid=fopen([name,'.avi']);
fseek(fid,0,'eof');
sizef=double(ftell(fid));
fclose(fid);
mem = memmapfile([name, '.avi'], 'Format',{'uint8' [1 sizef] 'data'});
raw_data=mem.Data.data;
start_look=20000;
header_string=strfind(raw_data(1:start_look),'hdrl');
n_header_bytes=double(typecast(raw_data(header_string+8:header_string+8+3),'uint32'));
header_entries=typecast(raw_data(header_string+12:header_string+12+n_header_bytes-1),'uint32');
try
nFrames=double(header_entries(5));
catch
    nFrames=0;
end
try
w=double(header_entries(9));
h=double(header_entries(10));
catch
    w=0;
    h=0;
end
if w==0 || h==0
    try
tv=VideoReader([name,'.avi']);
h=tv.Height;
w=tv.Width;
clear tv;
catch
    try
avi_parse=aviinfo([name,'.avi']);
h=avi_parse.Height;
w=avi_parse.Width;
    catch
h=272;
w=364;
    end
    end
end
if nFrames==0
    nFrames=floor(sizef/(h*w));
end

i=1;
buff_size=h*w;
raw_buffer=zeros(1,4);
% all_frames=[];
good_data=zeros(w,h,nFrames,'uint8');
size_ii=zeros(1,nFrames);
count=0;
prior_size=inf;
prior_idx=0;
pad=false;

while 1
    raw_buffer=[raw_buffer(end-3:end) raw_data(i:i+buff_size)];
    idxes=strfind(raw_buffer,'LIST');
    if ~isempty(idxes)
        find_list=double(idxes)+4+i-5;
    else
        find_list=[];
    end
    if ~isempty(find_list)
        size_list=sum(double(raw_data(find_list(:)+(0:3))).*[1 2^8 2^16 2^24],2);
        has_movi=false(1,length(find_list));
    for l=1:length(find_list)
        check_movi=strfind((raw_data(find_list(l)+4:find_list(l)+4+50-1)),'movi');
        if ~isempty(check_movi)
            has_movi(l)=true;
            chunk=raw_data(find_list(l)+4:find_list(l)+4+size_list(l)-1);
            find_dbs=strfind(chunk,'00db');
            all_frames=find_dbs+find_list(l)+8-1;
            for ii=1:length(all_frames)
                count=count+1;
                if count>1
                    if all_frames(ii)<prior_idx+prior_size-1
                        continue;
                    end
                end
                size_ii(count)=double(typecast(chunk(find_dbs(ii)+4:find_dbs(ii)+3+4),'uint32'));
                if mod(size_ii(count),h)==0 && count==1
                    w_new=size_ii(count)/h;
                    pad=w_new-w;
                    if pad>0
                    good_data=zeros(w_new,h,nFrames,'uint8');
                    end
                end
                if size_ii(count)==h*w_new
                good_data(:,:,count)=reshape(chunk(find_dbs(ii)+8:find_dbs(ii)+8+size_ii(count)-1),w_new,h);
                prior_idx=all_frames(ii)+4;
                prior_size=size_ii(count);
                i=double(all_frames(ii)+4+size_ii(count)-1);
                end
            end
        else
            i=i+buff_size;
        end
    end
    else
            i=i+buff_size;
    end
    if i>=sizef
        break;
    else
        buff_size=min(buff_size,sizef-i);
    end
    disp(['Percent Read: ',num2str(floor(i/sizef*100)),'%']);drawnow;
end
if ~any(has_movi)
    find_dbs=strfind(raw_data,'00db');
    sizes=sum(double(raw_data((find_dbs(:))+(4:7))).*[1 2^8 2^16 2^24],2);
    true_size=mode(sizes(sizes~=0));
    good_dbs=find_dbs(sizes==true_size);
    w_new=true_size/h;
    nFrames=length(good_dbs);
    good_data=zeros(w_new,h,nFrames,'uint8');
    for ii=1:nFrames
        try
            good_data(:,:,ii)=reshape(raw_data(good_dbs(ii)+8:good_dbs(ii)+8+true_size-1),w_new,h);
        catch
            if ii==nFrames
            good_data(:,:,ii)=[];
            end
        end
    end
else
    good_data(:,:,count+1:end)=[];
end
good_data=good_data(:,end:-1:1,:);
good_data=permute(good_data,[2 1 3]);
if pad>0
    good_data=good_data(:,1:w,:);
end
vw=VideoWriter(fullfile(outputdir,[file_name,'_fixed.mp4']),'mpeg-4');
vw.FrameRate=20;
open(vw)
for ii=1:size(good_data,3)
writeVideo(vw,uint8(good_data(:,:,ii)));
end
close(vw);
disp('mp4 write done.');