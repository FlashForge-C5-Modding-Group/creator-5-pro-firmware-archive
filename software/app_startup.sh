#!/bin/sh

WORK_DIR=/usr/prog
MACHINE=Creator5Pro
PID=0029

insmod /usr/prog/modules/soc_mcu.ko enable_jtag_debug=1

#wait for USB
sleep 2

#读取软件版本号(工厂升级完成后写入),文件不存在或读取失败时为空
DISK_SOFTWARE_VERSION=""
VERSION_FILE=/usr/prog/VERSION
if [ -f ${VERSION_FILE} ]; then
	if [ -r ${VERSION_FILE} ]; then
		DISK_SOFTWARE_VERSION=`cat ${VERSION_FILE} 2>/dev/null | head -n 1 | tr -d '\r\n'`
		if [ -z "${DISK_SOFTWARE_VERSION}" ]; then
			echo "warning: ${VERSION_FILE} is empty"
		fi
	else
		echo "warning: ${VERSION_FILE} is not readable"
	fi
else
	echo "warning: ${VERSION_FILE} not found"
fi
echo "software version: ${DISK_SOFTWARE_VERSION}"

if [ ! -d /usr/prog/etc ];then
        cp -rf /etc /usr/prog/
        sync
fi

mount /usr/prog/etc /etc

for i in 1 2 3 4;
do
  if [ ! -e /dev/sda$i ]; then
     echo "sda$i not exist"
	 if [ ! -e /dev/sda ];then
     	continue
	 else
	 	echo "find /dev/sda. start mount."
  		mount -t vfat -o,codepage=936,iocharset=utf8 /dev/sda /mnt
	 fi
  else
  	mount -t vfat -o,codepage=936,iocharset=utf8 /dev/sda$i /mnt
  fi

  if [ $? -ne 0 ]; then
        echo "mount /dev/sda or /dev/sda$i to /mnt failed"
        continue
  else
		# Creator5Pro-2.0.2.4-1.3.2-20261119.tgz
  		ls -1t /mnt/Creator5Pro-*.tgz
		if [ $? -eq 0 ];then
			UPDATEFILE=`ls -1t /mnt/Creator5Pro-*.tgz | head -n 1`
			if [ -f $UPDATEFILE ];then
				echo "find update file: ${UPDATEFILE}"
				#从文件名中截取版本号,如 Creator5Pro-2.0.2.4-1.3.2-20261119.tgz -> 2.0.2.4
				FILE_NAME=`basename ${UPDATEFILE}`
				TMP_NAME=${FILE_NAME%.tgz}
				TMP_NAME=${TMP_NAME#Creator5Pro-}
				USB_SOFTWARE_VERSION=${TMP_NAME%%-*}
				echo "usb software version: ${USB_SOFTWARE_VERSION}, disk software version: ${DISK_SOFTWARE_VERSION}"
				if [ -z "${DISK_SOFTWARE_VERSION}" ];then
					echo "warning: no software version recorded on disk, skip version check"
				elif [ "${USB_SOFTWARE_VERSION}" = "${DISK_SOFTWARE_VERSION}" ];then
					#版本相同,不执行升级流程,直接继续后续启动流程
					echo "software version is the same, skip update"
					umount /mnt
					break
				else
					echo "software version is different, need to update"
				fi

				rm -rf /usr/data/update
				cp -a ${UPDATEFILE} /usr/data/
				if [ $? -ne 0 ];then
					rm -rf /usr/data/Creator5Pro-*.tgz
					sync
					umount /mnt
					break
				fi
				sync
				mkdir -p /usr/data/update
				sync
				SRCFILE="/usr/data/`basename ${UPDATEFILE}`"
				if [ -f ${SRCFILE} ];then
					#cat /usr/prog/start.img > /dev/fb0
					#tar -xvf ${SRCFILE} -C /usr/data/update/
					export PATH=/usr/prog/openssl-1.0.2d/bin:$PATH
					export LD_LIBRARY_PATH=/usr/prog/openssl-1.0.2d/lib:$LD_LIBRARY_PATH
					/usr/prog/bin/unTar ${SRCFILE}
					sync
					#if [ ! -f /usr/data/update/runFirmwareExe.sh ];then
					#	tar -xvf ${SRCFILE} -C /usr/data/update/
					#fi
					sync
					rm -rf ${SRCFILE}
					rm /usr/prog/VERSION
					chmod a+x /usr/data/update/runFirmwareExe.sh
					/usr/data/update/runFirmwareExe.sh ${MACHINE} ${PID}
					if [ $? -eq 0 ];then
						umount /mnt
						rm -rf /usr/data/update
						sleep 100000
					fi
					umount /mnt
					rm -rf /usr/data/update
					break
				fi
			fi
		fi

		# software-2.0.2.4.tar.xz
        if [ -f /mnt/runFirmwareExe.sh ]; then
             #从文件名中截取版本号,如 software-2.0.2.4.tar.xz -> 2.0.2.4
             USB_SOFTWARE_VERSION=""
             SRC_FILE_NAME=`ls -1t /mnt/software-*.tar.xz 2>/dev/null | head -n 1`
             if [ -n "${SRC_FILE_NAME}" ];then
                 TMP_NAME=`basename ${SRC_FILE_NAME}`
                 TMP_NAME=${TMP_NAME%.tar.xz}
                 TMP_NAME=${TMP_NAME#software-}
                 USB_SOFTWARE_VERSION=${TMP_NAME%%-*}
                 echo "usb software version: ${USB_SOFTWARE_VERSION}, disk software version: ${DISK_SOFTWARE_VERSION}"
                 #版本相同,不执行升级流程,直接继续后续启动流程
                 if [ -n "${DISK_SOFTWARE_VERSION}" ] && [ "${USB_SOFTWARE_VERSION}" = "${DISK_SOFTWARE_VERSION}" ];then
                      echo "software version is the same, skip update"
                      umount /mnt
                      break
                 fi
             fi
			 rm /usr/prog/VERSION
             chmod a+x /mnt/runFirmwareExe.sh
             /mnt/runFirmwareExe.sh ${MACHINE} ${PID}
			 if [ $? -eq 0 ];then
				umount /mnt
				sleep 100000
			 fi
             umount /mnt
             break
        fi
        umount /mnt
  fi
done

CONTROL_DIR=/usr/prog/PROGRAM/control/
#CONTROL_VERSION=`ls -1t ${CONTROL_DIR} | head -n 1`
cd ${CONTROL_DIR}
CONTROL_VERSION=`ls -d [0-9]* | sort -Vr | head -n 1`
CONTRIL_FLAG=${CONTROL_DIR}${CONTROL_VERSION}/Update
#UpdateM
CONTRIL_M=${CONTROL_DIR}${CONTROL_VERSION}/Update    
echo "check update control file"
echo $CONTRIL_FLAG

if [ -f ${CONTRIL_FLAG} ] || [ -f ${CONTRIL_M} ];then
	cd ${CONTROL_DIR}${CONTROL_VERSION}
	rm /usr/data/logs/control_run.log
	sync
	./run.sh 2>&1 | tee -a /usr/data/logs/control_run.log
	sync
	reboot -f
fi

#rm /usr/data/logs/printer.log*
insmod /usr/prog/modules/8821cu.ko power_on=PB07

killall dhcpcd
killall adbserver.sh
sleep 1
killall adbd

TSNAME="Touchscreen"
EVENT=event1
for i in 1 2 3;
do
        file=/sys/class/input/event$i/device/name
        for name in `cat $file`
        do
                echo $name
        done
        if [ "$name" == $TSNAME ];then
               EVENT=event$i
               break;
        fi
done

echo $EVENT

#export TSLIBDIR=/usr/prog/tslib-1.12
#export TSLIB_TSEVENTTYPE=INPUT
#export TSLIB_CONSOLEDEVICE=none
#export TSLIB_FBDEVICE=/dev/fb0
#export TSLIB_TSDEVICE=/dev/input/$EVENT
#export TSLIB_CALIBFILE=/usr/prog/tslib-1.12/etc/pointercal
#export TSLIB_CONFFILE=/usr/prog/tslib-1.12/etc/ts.conf
#export TSLIB_PLUGINDIR=/usr/prog/tslib-1.12/lib/ts
#export QWS_MOUSE_PROTO=TSLIB:/dev/input/$EVENT
#export LD_PRELOAD=/usr/prog/tslib-1.12/lib/libts.so
#export QT_QPA_PLATFORM_PLUGIN_PATH=/usr/prog/qt-4.8.6/plugins
#export QT_QPA_PLATFORM=linuxfb:tty=/dev/fb0:size=480x800:mmsize=115x170:offset=0
#export QWS_DISPLAY=transformed:rot0:LinuxFB:mmWidth115:mmHeight170:0
#export QT_QWS_FONTDIR=/usr/prog/qt-4.8.6/lib/fonts
#export QT_QPA_GENERIC_PLUGINS=tslib
#export LD_LIBRARY_PATH=//usr/prog/qt-4.8.6/lib:$LD_LIBRARY_PATH

export LD_LIBRARY_PATH=/usr/prog/openssl-1.0.2d/lib:$LD_LIBRARY_PATH
export LD_LIBRARY_PATH=/usr/prog/curl-7.55.1/lib:$LD_LIBRARY_PATH
export LD_LIBRARY_PATH=/usr/prog/ffmpeg-402/lib:$LD_LIBRARY_PATH
export LD_LIBRARY_PATH=/usr/prog/x264/lib:$LD_LIBRARY_PATH
export LD_LIBRARY_PATH=/usr/prog/libffi-3.4.4/lib:$LD_LIBRARY_PATH
export LD_LIBRARY_PATH=/usr/prog/libsodium/lib:$LD_LIBRARY_PATH
export LD_LIBRARY_PATH=/usr/prog/opencv-4.2/lib:$LD_LIBRARY_PATH
export LD_LIBRARY_PATH=/usr/prog/mjpg-streamer:$LD_LIBRARY_PATH
export LD_LIBRARY_PATH=/usr/prog/nim/lib:$LD_LIBRARY_PATH
export LD_LIBRARY_PATH=/usr/prog/libzip-1.10.1/lib:$LD_LIBRARY_PATH

/usr/prog/bin/sys_start.sh &
chmod a+x /usr/prog/bin/mencoder

# 删除升级标识文件-USB升级
rm /usr/prog/VERSION
sync

insmod /usr/prog/modules/gt9xx_touch.ko gtp_i2c_bus_num=0 gtp_x_coords_min=0 gtp_y_coords_min=0 gtp_x_coords_max=800 gtp_y_coords_max=480 gtp_x_coords_flip=0 gtp_y_coords_flip=0 gtp_x_y_coords_exchange=0 gtp_version=0x4 gtp_regulator_name=-1 gtp_power_on_gpio=-1 gtp_reset_gpio=PC08 gtp_irq_gpio=PC07 gtp_max_touch_number=2

/usr/prog/PROGRAM/software/firmwareExe &
sleep 5

count=`ps |grep firmwareExe |grep -v "grep" |wc -l`
if [ 0 == $count ];then
	echo "restart"
	cd  /usr/prog/PROGRAM/software/
	softwareDir=$(ls -ld [0-9]* |awk '/^d/ {print $NF}')
	for SoftwareVer in $softwareDir
	do
    		echo $SoftwareVer
	done
	unzip -o /usr/prog/PROGRAM/software/$SoftwareVer/firmwareExe.zip -d /usr/prog/PROGRAM/software/
	sync
	sleep 2
	/usr/prog/PROGRAM/software/firmwareExe &
fi

