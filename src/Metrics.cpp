#include "Board.h"
#include <QFile>
#include <QStorageInfo>
#include <ifaddrs.h>
#include <cstring>
#ifdef Q_OS_MACOS
#include <mach/mach.h>
#include <IOKit/ps/IOPowerSources.h>
#include <IOKit/ps/IOPSKeys.h>
#include <net/if.h>
#include <net/if_dl.h>
#else
#include "DeviceHealth.h"
#include <linux/if_link.h>
#include <netpacket/packet.h>
#include <net/if.h>
#endif

QVariantMap Metrics::sample() {
    QVariantMap out;
    auto capacity = [](double used, double total) {
        return QString("%1 / %2 GB")
            .arg(used / 1073741824., 0, 'f', 1)
            .arg(total / 1073741824., 0, 'f', 1);
    };
    auto core = [&](int i, quint64 sum, quint64 free) {
        auto previous = last.value(i);
        last[i] = {sum, free};
        if (!previous.first || sum <= previous.first || free < previous.second)
            return 0.;
        return qBound(0., 1. - double(free - previous.second) / (sum - previous.first), 1.);
    };
    quint64 sum = 0, freeTicks = 0, received = 0, sent = 0;
#ifdef Q_OS_MACOS
    static mach_port_t host = mach_host_self();
    host_cpu_load_info_data_t cpu{};
    mach_msg_type_number_t n = HOST_CPU_LOAD_INFO_COUNT;
    if (host_statistics(host, HOST_CPU_LOAD_INFO, (host_info_t)&cpu, &n) == KERN_SUCCESS) {
        for (auto ticks : cpu.cpu_ticks)
            sum += ticks;
        freeTicks = cpu.cpu_ticks[CPU_STATE_IDLE];
    }
    natural_t count = 0;
    processor_info_array_t info = nullptr;
    if (host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &count, &info, &n) == KERN_SUCCESS) {
        QVariantList cores;
        for (unsigned int i = 0; i < count; i++) {
            auto ticks = info + i * CPU_STATE_MAX;
            quint64 all = 0;
            for (int j = 0; j < CPU_STATE_MAX; j++)
                all += static_cast<unsigned int>(ticks[j]);
            cores << core(i, all, ticks[CPU_STATE_IDLE]);
        }
        out["cores"] = cores;
        vm_deallocate(mach_task_self(), reinterpret_cast<vm_address_t>(info), n * sizeof(integer_t));
    }
    if (auto ps = IOPSCopyPowerSourcesInfo()) {
        auto list = IOPSCopyPowerSourcesList(ps);
        if (list && CFArrayGetCount(list) > 0) {
            auto d = IOPSGetPowerSourceDescription(ps, CFArrayGetValueAtIndex(list, 0));
            if (d) {
                auto capacity = (CFNumberRef)CFDictionaryGetValue(d, CFSTR(kIOPSCurrentCapacityKey));
                auto charging = (CFBooleanRef)CFDictionaryGetValue(d, CFSTR(kIOPSIsChargingKey));
                int percent = 0;
                if (capacity && CFNumberGetValue(capacity, kCFNumberIntType, &percent)) {
                    out["battery"] = percent;
                    out["batteryNote"] = charging && CFBooleanGetValue(charging) ? "Charging"
                                         : percent == 100                        ? "Full"
                                                                                 : "Discharging";
                }
            }
        }
        if (list)
            CFRelease(list);
        CFRelease(ps);
    }
    vm_statistics64_data_t vm{};
    n = HOST_VM_INFO64_COUNT;
    if (host_statistics64(host, HOST_VM_INFO64, (host_info64_t)&vm, &n) == KERN_SUCCESS) {
        double used = double(vm.active_count) + vm.wire_count + vm.compressor_page_count;
        double totalPages = used + vm.inactive_count + vm.free_count;
        out["memory"] = 100 * used / totalPages;
        out["memoryNote"] = capacity(used * vm_page_size, totalPages * vm_page_size);
    }
#else
    auto read = [](QString path) {
        QFile f(path);
        return f.open(QFile::ReadOnly) ? f.readAll().trimmed() : QByteArray();
    };
    auto lines = read("/proc/stat").split('\n');
    auto fields = lines.first().simplified().split(' ');
    QVariantList cores;
    for (int i = 1; i < lines.size() && lines[i].startsWith("cpu"); i++) {
        auto row = lines[i].simplified().split(' ');
        quint64 all = 0;
        for (int j = 1; j <= 8; j++)
            all += row.value(j).toULongLong();
        cores << core(i - 1, all, row.value(4).toULongLong() + row.value(5).toULongLong());
    }
    out["cores"] = cores;
    for (int i = 1; i <= 8; ++i)
        sum += fields.value(i).toULongLong();
    freeTicks = fields.value(4).toULongLong() + fields.value(5).toULongLong();
    QMap<QByteArray, double> mem;
    for (auto line : read("/proc/meminfo").split('\n')) {
        auto f = line.simplified().split(' ');
        mem[f.value(0)] = f.value(1).toDouble();
    }
    if (mem["MemTotal:"] && mem.contains("MemAvailable:"))
        out["memory"] = 100 * (1 - mem["MemAvailable:"] / mem["MemTotal:"]);
    out["memoryNote"] =
        capacity((mem["MemTotal:"] - mem["MemAvailable:"]) * 1024, mem["MemTotal:"] * 1024);
    for (const auto key : {"MemAvailable", "MemTotal", "Cached", "SwapTotal", "SwapFree"}) {
        const auto field = QByteArray(key) + ":";
        if (mem.contains(field)) out[key] = mem[field] / 1024.; // MiB
    }
    out.insert(DeviceHealth::sample());
#endif
    if (total && sum > total && freeTicks >= idle)
        out["cpu"] = qBound(0., 100 * (1. - double(freeTicks - idle) / (sum - total)), 100.);
    total = sum;
    idle = freeTicks;
    QStringList interfaces;
    ifaddrs *list = nullptr;
    if (!getifaddrs(&list)) {
        for (auto p = list; p; p = p->ifa_next) {
            if (!p->ifa_addr || !p->ifa_data || !strcmp(p->ifa_name, "lo") || !strcmp(p->ifa_name, "lo0"))
                continue;
#ifdef Q_OS_MACOS
            if (p->ifa_addr->sa_family != AF_LINK)
                continue;
            auto s = static_cast<if_data *>(p->ifa_data);
            received += s->ifi_ibytes;
            sent += s->ifi_obytes;
#else
            if (p->ifa_addr->sa_family != AF_PACKET)
                continue;
            auto s = static_cast<rtnl_link_stats *>(p->ifa_data);
            const auto path = "/sys/class/net/" + QString::fromLocal8Bit(p->ifa_name) + "/statistics/";
            bool ok = false;
            const auto down = read(path + "rx_bytes").toULongLong(&ok);
            received += ok ? down : s->rx_bytes;
            const auto up = read(path + "tx_bytes").toULongLong(&ok);
            sent += ok ? up : s->tx_bytes;
#endif
            if ((p->ifa_flags & IFF_UP) && (p->ifa_flags & IFF_RUNNING))
                interfaces << QString::fromLocal8Bit(p->ifa_name);
        }
        out["interfaces"] = interfaces;
        out["rxBytes"] = received;
        out["txBytes"] = sent;
        freeifaddrs(list);
        if (elapsed.isValid() && elapsed.elapsed() > 0) {
            auto dt = elapsed.elapsed() * 1.024;
            out["rx"] = received >= rx ? (received - rx) / dt : 0.;
            out["tx"] = sent >= tx ? (sent - tx) / dt : 0.;
        }
        rx = received;
        tx = sent;
        elapsed.start();
    }
    auto disk = QStorageInfo::root();
    disk.refresh();
    if (disk.bytesTotal() > 0)
        out["disk"] = 100. * (1. - double(disk.bytesAvailable()) / disk.bytesTotal());
    out["diskNote"] = capacity(disk.bytesTotal() - disk.bytesAvailable(), disk.bytesTotal());
    double load[3] = {};
    if (getloadavg(load, 3) == 3) {
        out["load"] = load[0];
        out["load5"] = load[1];
        out["load15"] = load[2];
    }
    if (disk.bytesTotal() > 0) {
        out["diskFree"] = disk.bytesAvailable();
        out["diskFs"] = QString::fromLatin1(disk.fileSystemType());
    }
    return out;
}
