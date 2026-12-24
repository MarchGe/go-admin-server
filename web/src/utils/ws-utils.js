import config from "../config"

/**
 * 根据当前页面地址推导 WebSocket 协议：https 页面使用 wss，http 页面使用 ws
 */
function getWsProtocol() {
    return window.location.protocol === "https:" ? "wss:" : "ws:"
}

/**
 * 构建同源 WebSocket 地址：ws(s)://<当前host><serverContextPath><path>
 * @param path 以 "/" 开头的接口路径，可携带查询参数
 */
function buildWsUrl(path) {
    return getWsProtocol() + "//" + window.location.host + config.serverContextPath + path
}

export {buildWsUrl}
